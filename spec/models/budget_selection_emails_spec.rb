require "rails_helper"

describe Budget, "deferred selection emails" do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading) }
  let!(:investment) do
    create(:budget_investment, heading: budget.heading, feasibility: "feasible", valuation_finished: true)
  end

  def make_current(budget, kind, price_phase_next: false)
    phases = budget.phases
    phases.update_all(enabled: false)
    phases.where(kind: kind).update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)
    return unless price_phase_next

    phases.where(kind: "publishing_prices")
          .update_all(enabled: true, starts_at: 1.week.from_now, ends_at: 2.weeks.from_now)
  end

  describe ".send_deferred_selection_emails" do
    before { make_current(budget, "valuating") }

    it "sends the kept-back mail at once when the budget has no price phase" do
      investment.update_column(:selection_email_deferred, true)

      expect { Budget.send_deferred_selection_emails }
        .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(investment)

      expect(investment.reload).not_to be_selection_email_deferred
      expect(investment.email_on_selected_sent_at).to be_present
    end

    it "tells the author of a selected proposal that it was selected" do
      investment.update_columns(selection_email_deferred: true, selected: true)

      expect { Budget.send_deferred_selection_emails }
        .to have_enqueued_mail(Mailer, :budget_investment_selected).with(investment)
    end

    it "ignores proposals whose mail was not kept back" do
      expect { Budget.send_deferred_selection_emails }.not_to have_enqueued_mail

      expect(investment.reload.email_on_selected_sent_at).to be_nil
    end

    it "clears the flag without a second mail when the mail already went out" do
      investment.update_columns(selection_email_deferred: true, email_on_selected_sent_at: 1.day.ago)

      expect { Budget.send_deferred_selection_emails }.not_to have_enqueued_mail

      expect(investment.reload).not_to be_selection_email_deferred
    end

    it "waits for the criteria check, so that nobody hears about the selection before its result" do
      investment.update_columns(selection_email_deferred: true, selected: true, valuation_finished: false)

      expect { Budget.send_deferred_selection_emails }.not_to have_enqueued_mail
      expect(investment.reload).to be_selection_email_deferred

      investment.update_column(:valuation_finished, true)

      expect { 2.times { Budget.send_deferred_selection_emails } }
        .to have_enqueued_mail(Mailer, :budget_investment_selected).with(investment).once
    end

    # pins today's behaviour: a kept-back proposal that turned unfeasible is dropped silently
    it "clears the flag without a mail when the proposal is no longer feasible" do
      investment.update_columns(selection_email_deferred: true, feasibility: "unfeasible")

      expect { Budget.send_deferred_selection_emails }.not_to have_enqueued_mail

      expect(investment.reload).not_to be_selection_email_deferred
      expect(investment.email_on_selected_sent_at).to be_nil
    end

    # pins today's behaviour: once the voting is over the kept-back mail is dropped, not sent
    it "clears the flag without a mail when the budget has finished" do
      make_current(budget, "finished")
      investment.update_column(:selection_email_deferred, true)

      expect { Budget.send_deferred_selection_emails }.not_to have_enqueued_mail

      expect(investment.reload).not_to be_selection_email_deferred
      expect(investment.email_on_selected_sent_at).to be_nil
    end
  end

  describe "#non_selection_public?" do
    def enable(kind, starts_at)
      budget.phases.where(kind: kind)
            .update_all(enabled: true, starts_at: starts_at, ends_at: starts_at + 1.week)
    end

    it "waits for the price phase" do
      make_current(budget, "valuating", price_phase_next: true)
      expect(Budget.find(budget.id)).not_to be_non_selection_public

      make_current(budget, "publishing_prices")
      expect(Budget.find(budget.id)).to be_non_selection_public
    end

    it "waits for the voting when the budget has no price phase, unlike a selection" do
      make_current(budget, "valuating")
      enable("balloting", 1.week.from_now)

      expect(Budget.find(budget.id)).not_to be_non_selection_public
      expect(Budget.find(budget.id)).to be_selection_public

      make_current(budget, "balloting")
      expect(Budget.find(budget.id)).to be_non_selection_public
    end

    it "is not held back when the budget has neither of the two phases" do
      make_current(budget, "valuating")

      expect(Budget.find(budget.id)).to be_non_selection_public
    end
  end

  describe ".send_unselected_emails" do
    let!(:selected) do
      create(:budget_investment, heading: budget.heading, feasibility: "feasible", valuation_finished: true,
                                 selected: true)
    end

    def start(kind, on)
      make_current(budget, kind)
      budget.phases.where(kind: kind).update_all(starts_at: on, ends_at: 1.month.from_now)
    end

    %w[publishing_prices balloting].each do |kind|
      it "tells the author of an untouched proposal once when #{kind} has started" do
        start(kind, 1.day.ago)

        expect { 2.times { Budget.send_unselected_emails } }
          .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(investment).once

        expect(investment.reload.email_on_selected_sent_at).to be_present
        expect(selected.reload.email_on_selected_sent_at).to be_nil
      end
    end

    it "catches up on a night that was missed" do
      start("publishing_prices", 6.days.ago)

      expect { Budget.send_unselected_emails }
        .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(investment)
    end

    it "sends no late mails to a phase that has been running for longer than a week" do
      start("publishing_prices", 9.days.ago)

      expect { Budget.send_unselected_emails }.not_to have_enqueued_mail
    end

    it "sends nothing before the selection is public" do
      make_current(budget, "valuating", price_phase_next: true)

      expect { Budget.send_unselected_emails }.not_to have_enqueued_mail
    end

    it "sends nothing while no proposal of the budget is selected yet" do
      selected.update_column(:selected, false)
      start("publishing_prices", 1.day.ago)

      expect { Budget.send_unselected_emails }.not_to have_enqueued_mail
    end

    it "sends nothing while the criteria check is still open and catches up once it is finished" do
      investment.update_column(:valuation_finished, false)
      start("publishing_prices", 1.day.ago)

      expect { Budget.send_unselected_emails }.not_to have_enqueued_mail
      expect(investment.reload.email_on_selected_sent_at).to be_nil

      investment.update_column(:valuation_finished, true)

      expect { Budget.send_unselected_emails }
        .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(investment).once
    end

    it "sends no second rejection to an author who was not preselected" do
      budget.update_column(:max_preselected, 1)
      selected.update_column(:physical_votes, 10)
      expect { budget.update_preselected_investments }
        .to have_enqueued_mail(Mailer, :budget_investment_not_preselected).with(investment)
      start("publishing_prices", 1.day.ago)

      expect { Budget.send_unselected_emails }.not_to have_enqueued_mail
    end

    it "still tells the author of a preselected proposal that it was not selected in the end" do
      budget.update_column(:max_preselected, 1)
      investment.update_column(:physical_votes, 10)
      budget.update_preselected_investments
      start("publishing_prices", 1.day.ago)

      expect { Budget.send_unselected_emails }
        .to have_enqueued_mail(Mailer, :budget_investment_unselected).with(investment).once
    end

    %w[unfeasible undecided].each do |feasibility|
      it "sends nothing for an #{feasibility} proposal" do
        investment.update_column(:feasibility, feasibility)
        start("publishing_prices", 1.day.ago)

        expect { Budget.send_unselected_emails }.not_to have_enqueued_mail
      end
    end
  end

  describe ".selection_public_ids" do
    it "lists the budgets whose selection may be shown" do
      public_budget = create(:budget, :with_heading)
      hidden_budget = create(:budget, :with_heading)
      make_current(public_budget, "valuating")
      make_current(hidden_budget, "valuating", price_phase_next: true)

      ids = Budget.selection_public_ids

      expect(ids).to include public_budget.id
      expect(ids).not_to include hidden_budget.id
    end
  end
end
