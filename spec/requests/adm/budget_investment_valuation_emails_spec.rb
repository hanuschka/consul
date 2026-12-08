require "rails_helper"

# The result of the criteria check (feasibility) is mailed to the author of a budget proposal.
describe "Feasibility emails from the /adm valuation forms", type: :request do
  include ActiveJob::TestHelper

  let(:investment) { create(:budget_investment) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  describe "a valuator saves the valuation form" do
    let(:valuator) { create(:valuator) }

    before do
      Budget::ValuatorAssignment.create!(valuator: valuator, investment: investment)
      login_as(valuator.user)
    end

    def valuate(feasibility, valuation_finished: true)
      patch adm_valuation_investment_path(investment), params: { budget_investment: {
        feasibility: feasibility, valuator_explanation: "<p>Explanation</p>",
        valuation_finished: valuation_finished ? "1" : "0"
      }}
    end

    it "tells the author a proposal meets the criteria" do
      expect { valuate("feasible") }
        .to have_enqueued_mail(Mailer, :budget_investment_feasible).with(investment)

      expect(investment.reload.email_on_feasibility_sent_at).to be_present
    end

    it "tells the author a proposal meets the criteria with changes" do
      expect { valuate("feasible_with_changes") }
        .to have_enqueued_mail(Mailer, :budget_investment_feasible_with_changes).with(investment)

      expect(investment.reload).to be_feasible_with_changes
    end

    it "does not send budget_investment_feasible for a proposal feasible with changes" do
      expect { valuate("feasible_with_changes") }
        .not_to have_enqueued_mail(Mailer, :budget_investment_feasible)
    end

    it "tells the author a proposal does not meet the criteria" do
      expect { valuate("unfeasible") }
        .to have_enqueued_mail(Mailer, :budget_investment_unfeasible).with(investment)

      expect(investment.reload).to be_unfeasible
    end

    it "sends nothing while the valuation is not finished" do
      expect { valuate("feasible_with_changes", valuation_finished: false) }.not_to have_enqueued_mail

      expect(investment.reload).to be_feasible_with_changes
      expect(investment.email_on_feasibility_sent_at).to be_nil
    end

    it "sends nothing for a proposal still undecided" do
      expect { valuate("undecided") }.not_to have_enqueued_mail

      expect(investment.reload.valuation_finished).to be true
    end

    it "sends only the first result, not a changed one" do
      valuate("feasible")

      expect { valuate("feasible_with_changes") }.not_to have_enqueued_mail

      expect(investment.reload).to be_feasible_with_changes
    end

    it "sends nothing when the explanation is missing and the form is refused" do
      expect do
        patch adm_valuation_investment_path(investment), params: { budget_investment: {
          feasibility: "feasible_with_changes", valuator_explanation: "", valuation_finished: "1"
        }}
      end.not_to have_enqueued_mail

      expect(response).to have_http_status(:unprocessable_entity)
      expect(investment.reload.valuation_finished).to be false
    end

    it "sends nothing for a proposal the valuator is not assigned to" do
      other = create(:budget_investment)

      expect do
        patch adm_valuation_investment_path(other), params: { budget_investment: {
          feasibility: "feasible", valuation_finished: "1"
        }}
      end.not_to have_enqueued_mail

      expect(other.reload.valuation_finished).to be false
    end
  end

  describe "staff save the feasibility editor of a proposal" do
    let(:admin) { create(:administrator).user }
    let(:projekt_phase) { investment.budget.projekt_phase }

    before { login_as(admin) }

    def save_feasibility(feasibility, valuation_finished: true)
      patch adm_projekts_phase_budget_investment_path(projekt_phase, investment),
            params: { editor: "feasibility", budget_investment: {
              feasibility: feasibility, valuator_explanation: "<p>Explanation</p>",
              valuation_finished: valuation_finished ? "1" : "0"
            }},
            headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    it "tells the author a proposal meets the criteria with changes" do
      expect { save_feasibility("feasible_with_changes") }
        .to have_enqueued_mail(Mailer, :budget_investment_feasible_with_changes).with(investment)

      expect(investment.reload.email_on_feasibility_sent_at).to be_present
    end

    it "sends nothing while the valuation is not finished" do
      expect { save_feasibility("feasible_with_changes", valuation_finished: false) }
        .not_to have_enqueued_mail(Mailer, :budget_investment_feasible_with_changes)

      expect(investment.reload).to be_feasible_with_changes
    end

    # pins today's behaviour: /adm only mails when the feasibility field is sent. The form always
    # sends it, but a request with only the finished box sends nothing here, while the API mails
    it "sends nothing when only the finished box is saved" do
      investment.update_columns(feasibility: "feasible_with_changes", valuator_explanation: "<p>Why</p>")

      expect do
        patch adm_projekts_phase_budget_investment_path(projekt_phase, investment),
              params: { editor: "feasibility", budget_investment: { valuation_finished: "1" }},
              headers: { "Accept" => "text/vnd.turbo-stream.html" }
      end.not_to have_enqueued_mail(Mailer, :budget_investment_feasible_with_changes)

      expect(investment.reload.valuation_finished).to be true
    end

    it "mails for a projekt manager who may manage the projekt" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, projekt: projekt_phase.projekt, projekt_manager: manager,
                                          permissions: ["manage"])
      login_as(manager.user)

      expect { save_feasibility("feasible_with_changes") }
        .to have_enqueued_mail(Mailer, :budget_investment_feasible_with_changes).with(investment)
    end

    it "sends nothing for a projekt manager of another projekt" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, projekt: create(:projekt), projekt_manager: manager,
                                          permissions: ["manage"])
      login_as(manager.user)

      expect { save_feasibility("feasible_with_changes") }.not_to have_enqueued_mail

      expect(investment.reload.valuation_finished).to be false
    end
  end
end
