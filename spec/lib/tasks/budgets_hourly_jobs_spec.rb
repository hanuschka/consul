require "rails_helper"

# The hourly budget jobs from config/schedule.rb around a phase change during the day.
describe "Hourly budget jobs around a phase change" do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading) }
  let(:change) { Time.zone.local(2027, 3, 10, 14, 0) }
  let!(:leader) { investment(30) }
  let!(:runner_up) { investment(20) }

  before { budget.update_columns(phase: "selecting", max_preselected: 1) }
  after { travel_back }

  def investment(votes, **attributes)
    create(:budget_investment, heading: budget.heading, feasibility: "feasible", physical_votes: votes,
                               valuation_finished: true, **attributes)
  end

  def schedule(periods)
    budget.phases.where.not(kind: periods.keys).update_all(enabled: false)
    periods.each do |kind, (starts_at, ends_at)|
      budget.phases.where(kind: kind).update_all(enabled: true, starts_at: starts_at, ends_at: ends_at)
    end
  end

  def run(name)
    task = Rake::Task[name]
    task.reenable
    task.invoke
  end

  def run_all(time)
    travel_to(time)
    run("budgets:process_preselected_investments")
    run("budgets:send_deferred_selection_emails")
    run("budgets:update_cached_current_phase")
  end

  context "when the support phase ends at 14:00" do
    before { schedule("selecting" => [change - 5.days, change], "valuating" => [change, change + 5.days]) }

    it "mails nobody before" do
      expect { run_all(change - 1.minute) }.not_to have_enqueued_mail
    end

    it "mails the preselection by 15:00 and not again at night" do
      expect { run_all(change + 1.hour) }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader).once
        .and have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(runner_up).once

      expect { [2, 11, 12].each { |hours| run_all(change + hours.hours) } }.not_to have_enqueued_mail
    end

    it "still preselects when the stored phase is refreshed first" do
      travel_to(change + 1.minute)
      run("budgets:update_cached_current_phase")

      expect { run_all(change + 1.hour) }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader).once
      expect(budget.reload.phase).to eq "valuating"
    end
  end

  it "preselects also when the valuation was over before the job ran" do
    schedule("selecting" => [change - 5.days, change], "valuating" => [change, change + 30.minutes],
             "publishing_prices" => [change + 30.minutes, change + 5.days])

    expect { run_all(change + 1.hour) }
      .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader).once
    expect(budget.reload.phase).to eq "publishing_prices"
  end

  it "makes no late preselection for a valuation that ended long ago" do
    schedule("selecting" => [change - 9.days, change - 8.days],
             "valuating" => [change - 8.days, change - 3.days],
             "publishing_prices" => [change - 3.days, change + 5.days])

    expect { run_all(change) }.not_to have_enqueued_mail(Mailer, :budget_investment_preselected)
    expect(budget.reload.phase).to eq "publishing_prices"
  end

  context "when the price phase begins at 14:00" do
    before do
      budget.update_columns(phase: "valuating")
      schedule("valuating" => [change - 5.days, change], "publishing_prices" => [change, change + 5.days])
      leader.update_columns(selected: true, selection_email_deferred: true)
    end

    it "mails the selection within the hour, each author once" do
      expect { [10, 70, 130].each { |minutes| run_all(change + minutes.minutes) } }
        .to have_enqueued_mail(Mailer, :budget_investment_selected).with(leader).once
        .and have_enqueued_mail(Mailer, :budget_investment_unselected).with(runner_up).once
    end

    it "leaves the staff the rest of the day when they select only after the phase has begun" do
      leader.update_columns(selected: false, selection_email_deferred: false)
      run_all(change + 10.minutes)
      leader.update_columns(selected: true)

      expect { run_all(change + 70.minutes) }
        .not_to have_enqueued_mail(Mailer, :budget_investment_unselected)

      travel_to(change + 11.hours)
      expect { run("budgets:send_unselected_emails") }
        .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(runner_up).once
    end
  end
end
