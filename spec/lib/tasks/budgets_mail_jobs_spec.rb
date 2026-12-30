require "rails_helper"

# The recurring budget jobs from config/schedule.rb and the emails they send.
describe "Recurring budget jobs and their emails" do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading) }

  def make_current(kind, price_phase_next: false)
    phases = budget.phases
    phases.update_all(enabled: false)
    phases.where(kind: kind).update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)
    return unless price_phase_next

    phases.where(kind: "publishing_prices")
          .update_all(enabled: true, starts_at: 1.week.from_now, ends_at: 2.weeks.from_now)
  end

  def investment(votes, **attributes)
    create(:budget_investment, heading: budget.heading, feasibility: "feasible", physical_votes: votes,
                               valuation_finished: true, **attributes)
  end

  def run(name)
    task = Rake::Task[name]
    task.reenable
    task.invoke
  end

  describe "budgets:process_preselected_investments" do
    let!(:leader) { investment(30) }
    let!(:runner_up) { investment(20) }

    before { budget.update_columns(phase: "selecting", max_preselected: 1) }

    it "mails the preselected and the not preselected authors once valuation is current" do
      make_current("valuating")

      expect { run("budgets:process_preselected_investments") }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader)
        .and have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(runner_up)

      expect(budget.reload.phase).to eq "valuating"
    end

    it "sends nothing while the support phase is current" do
      make_current("selecting")

      expect { run("budgets:process_preselected_investments") }
        .not_to have_enqueued_mail(Mailer, :budget_investment_preselected)

      expect(budget.reload.phase).to eq "selecting"
    end

    it "leaves out a proposal whose criteria check is not finished" do
      leader.update_columns(valuation_finished: false, email_on_feasibility_sent_at: nil)
      make_current("valuating")

      expect { run("budgets:process_preselected_investments") }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(runner_up).once
        .and have_enqueued_mail(Mailer, :budget_investment_preselected).once

      expect(leader.reload).not_to be_preselected
    end

    # pins today's behaviour: the budget moves on to valuation but nobody is mailed without a limit
    it "sends nothing when the budget has no preselection limit" do
      budget.update_column(:max_preselected, 0)
      make_current("valuating")

      expect { run("budgets:process_preselected_investments") }
        .not_to have_enqueued_mail(Mailer, :budget_investment_not_preselected)

      expect(budget.reload.phase).to eq "valuating"
    end
  end

  describe "budgets:send_deferred_selection_emails" do
    let!(:kept_back) { investment(0, selected: true, selection_email_deferred: true) }

    it "mails the kept-back budget_investment_selected once the selection is public" do
      make_current("publishing_prices")

      expect { run("budgets:send_deferred_selection_emails") }
        .to have_enqueued_mail(Mailer, :budget_investment_selected).with(kept_back)

      expect(kept_back.reload.email_on_selected_sent_at).to be_present
    end

    it "keeps budget_investment_selected back while the price phase is still ahead" do
      make_current("valuating", price_phase_next: true)

      expect { run("budgets:send_deferred_selection_emails") }
        .not_to have_enqueued_mail(Mailer, :budget_investment_selected)

      expect(kept_back.reload).to be_selection_email_deferred
    end
  end

  describe "budgets:send_unselected_emails" do
    it "mails budget_investment_unselected for proposals nobody touched once the selection is public" do
      investment(10, selected: true)
      untouched = investment(0)
      make_current("publishing_prices")

      expect { 2.times { run("budgets:send_unselected_emails") } }
        .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(untouched).once
    end
  end

  describe "budgets:update_cached_current_phase" do
    it "sends no email when a budget moves on to the next phase" do
      investment(30, selected: true, selection_email_deferred: true)
      budget.update_columns(phase: "selecting", max_preselected: 1)
      make_current("publishing_prices")

      expect { run("budgets:update_cached_current_phase") }.not_to have_enqueued_mail

      expect(budget.reload.phase).to eq "publishing_prices"
    end
  end

  # Both jobs in the order of config/schedule.rb.
  describe "the nights of a budget that counted as finished" do
    let!(:leader) { investment(30) }
    let!(:runner_up) { investment(20) }

    before { budget.update_columns(phase: "finished", max_preselected: 1) }

    def night
      run("budgets:process_preselected_investments")
      run("budgets:update_cached_current_phase")
    end

    it "preselects and mails once when its support phase ends" do
      make_current("selecting")
      expect { night }.not_to have_enqueued_mail

      make_current("valuating")
      expect { 2.times { night } }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader).once
        .and have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(runner_up).once

      expect(leader.reload).to be_preselected
      expect(runner_up.reload).not_to be_preselected
    end

    it "sends no late mail when its support phase is already over" do
      make_current("valuating")

      expect { 2.times { night } }.not_to have_enqueued_mail

      expect(budget.reload.phase).to eq "valuating"
      expect(leader.reload).not_to be_preselected
    end
  end
end
