require "rails_helper"

describe Budget, "preselection" do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading) }

  def investment(votes, feasibility: "feasible", valuation_finished: feasibility == "feasible")
    create(:budget_investment, heading: budget.heading, feasibility: feasibility, physical_votes: votes,
                               valuation_finished: valuation_finished)
  end

  # The proposals whose authors were sent this mail.
  def mailed(name)
    enqueued_jobs.map { |job| ActiveJob::Arguments.deserialize(job["arguments"]) }
                 .select { |arguments| arguments[1] == name.to_s }
                 .flat_map { |arguments| arguments.last[:args] }
  end

  def make_current(budget, kind)
    phases = budget.phases
    phases.update_all(enabled: false)
    phases.where(kind: kind).update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)
  end

  describe "#update_preselected_investments" do
    let!(:leader) { investment(30) }
    let!(:runner_up) { investment(20) }
    let!(:third) { investment(10) }
    let!(:unfeasible_leader) { investment(50, feasibility: "unfeasible") }
    let!(:undecided_leader) { investment(40, feasibility: "undecided") }

    before { budget.update_column(:max_preselected, 2) }

    it "preselects the feasible proposals with the most votes" do
      budget.update_preselected_investments

      expect(leader.reload).to be_preselected
      expect(runner_up.reload).to be_preselected
      expect(third.reload).not_to be_preselected
    end

    it "ignores proposals that are not feasible, however many votes they have" do
      budget.update_preselected_investments

      expect(unfeasible_leader.reload).not_to be_preselected
      expect(undecided_leader.reload).not_to be_preselected
    end

    it "resets the preselection made earlier" do
      third.update_column(:preselected, true)
      unfeasible_leader.update_column(:preselected, true)

      budget.update_preselected_investments

      expect(third.reload).not_to be_preselected
      expect(unfeasible_leader.reload).not_to be_preselected
    end

    it "tells the author of each preselected proposal" do
      expect { budget.update_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).exactly(:twice)
    end

    it "mails about the proposal with the most votes" do
      expect { budget.update_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader)
    end

    it "tells the author of a feasible proposal that was not preselected" do
      expect { budget.update_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(third).once
    end

    it "sends no mail for proposals that are not feasible" do
      expect { budget.update_preselected_investments }
        .not_to have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(unfeasible_leader)
    end

    it "preselects all feasible proposals when there are fewer than the limit" do
      budget.update_column(:max_preselected, 5)

      expect { budget.update_preselected_investments }
        .not_to have_enqueued_mail(Mailer, :budget_investment_not_preselected)

      expect(budget.investments.preselected).to contain_exactly(leader, runner_up, third)
    end

    it "takes every proposal that is tied with the last place, even above the limit" do
      budget.update_column(:max_preselected, 10)
      7.times { |n| investment(100 + n) }
      tenth = third
      eleventh = investment(10)
      below = investment(9)

      expect { budget.update_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(tenth).once
        .and have_enqueued_mail(Mailer, :budget_investment_preselected).with(eleventh).once
        .and have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(below).once

      expect(mailed(:budget_investment_not_preselected)).to contain_exactly(below)
      expect(budget.investments.preselected.count).to eq 11
      expect(below.reload).not_to be_preselected
    end

    it "counts online and physical supports alike when it looks for ties" do
      supported_online = investment(19)
      supported_online.vote_by(voter: create(:user), vote: "yes")

      budget.update_preselected_investments

      expect(budget.investments.preselected).to contain_exactly(leader, runner_up, supported_online)
    end

    it "counts a proposal without a number of physical supports as having none" do
      without_number = investment(5)
      without_number.update_column(:physical_votes, nil)
      budget.update_column(:max_preselected, 3)

      budget.update_preselected_investments

      expect(budget.investments.preselected).to contain_exactly(leader, runner_up, third)
      expect(mailed(:budget_investment_not_preselected)).to contain_exactly(without_number)
    end

    it "saves a proposal without a number of physical supports" do
      expect(investment(nil).total_votes).to eq 0
    end

    it "takes a later preselection as good news, after which a rejection is news again" do
      budget.update_preselected_investments
      expect(third.reload.rejection_email_sent_at).to be_present

      budget.update_column(:max_preselected, 3)
      budget.update_preselected_investments

      expect(third.reload.rejection_email_sent_at).to be_nil
    end

    context "with a proposal that meets the criteria but whose check is still open" do
      before { investment(60, valuation_finished: false) }

      it "leaves it out and gives its place to the next proposal" do
        budget.update_preselected_investments

        expect(budget.investments.preselected).to contain_exactly(leader, runner_up)
      end

      it "sends its author neither of the two mails" do
        budget.update_preselected_investments

        expect(mailed(:budget_investment_preselected)).to contain_exactly(leader, runner_up)
        expect(mailed(:budget_investment_not_preselected)).to contain_exactly(third)
      end
    end

    it "does nothing when no limit is set" do
      leader.update_column(:preselected, true)
      budget.update_column(:max_preselected, 0)

      expect { budget.update_preselected_investments }.not_to have_enqueued_mail

      expect(leader.reload).to be_preselected
      expect(runner_up.reload).not_to be_preselected
    end
  end

  describe ".process_preselected_investments" do
    let!(:leader) { investment(30) }
    let!(:runner_up) { investment(20) }

    before do
      budget.update_columns(phase: "selecting", max_preselected: 1)
    end

    it "moves a budget to the valuation phase once that phase is current" do
      make_current(budget, "valuating")

      Budget.process_preselected_investments

      expect(budget.reload.phase).to eq "valuating"
    end

    it "preselects and tells the authors when the valuation phase starts" do
      make_current(budget, "valuating")

      expect { Budget.process_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_preselected).with(leader).once

      expect(leader.reload).to be_preselected
      expect(runner_up.reload).not_to be_preselected
    end

    it "tells the authors of the other feasible proposals they were not preselected" do
      make_current(budget, "valuating")

      expect { Budget.process_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(runner_up).once
    end

    it "leaves a budget alone while the supporting phase is still current" do
      make_current(budget, "selecting")

      expect { Budget.process_preselected_investments }.not_to have_enqueued_mail

      expect(budget.reload.phase).to eq "selecting"
      expect(leader.reload).not_to be_preselected
    end

    it "does the work only once" do
      make_current(budget, "valuating")
      Budget.process_preselected_investments
      enqueued_jobs.clear

      expect { Budget.process_preselected_investments }.not_to have_enqueued_mail
    end

    # pins today's behaviour: only budgets whose cached phase column is still "selecting" are looked at
    it "ignores a budget whose cached phase is not selecting, even if valuation is current" do
      budget.update_column(:phase, "accepting")
      make_current(budget, "valuating")

      expect { Budget.process_preselected_investments }.not_to have_enqueued_mail

      expect(budget.reload.phase).to eq "accepting"
    end
  end
end
