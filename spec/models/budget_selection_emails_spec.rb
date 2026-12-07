require "rails_helper"

describe Budget, "deferred selection emails" do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading) }
  let!(:investment) do
    create(:budget_investment, heading: budget.heading, feasibility: "feasible")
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
