require "rails_helper"

describe "The review result in the /adm forms of a budget investment", type: :request do
  let(:investment) do
    create(:budget_investment, feasibility: "feasible", valuator_explanation: "<p>Meets the criteria</p>")
  end
  let(:budget) { investment.budget }
  let(:projekt_phase) { budget.projekt_phase }
  let(:result) { "<p>Can be built <a href=\"https://example.org\">in spring</a></p><ul><li>Oak</li></ul>" }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  describe "staff on the page of the proposal" do
    let(:url) { adm_projekts_phase_budget_investment_path(projekt_phase, investment) }

    before { login_as(create(:administrator).user) }

    def save_result
      patch url, params: { editor: "review_result", budget_investment: { review_result: result }},
                 headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    def result_form
      get url
      expect(response).to have_http_status(:ok)
      Capybara.string(response.body)
              .find("input[name='editor'][value='review_result']", visible: :all)
              .find(:xpath, "ancestor::form", visible: :all)
    end

    it "saves the result with its formatting, leaves the criteria note alone and mails nobody" do
      open_step("valuating")

      expect { save_result }.not_to have_enqueued_mail

      expect(response.body).to include(I18n.t("adm.attribute.update.success"))
      expect(investment.reload.review_result).to eq result
      expect(investment.valuator_explanation).to eq "<p>Meets the criteria</p>"
    end

    it "keeps the result when the criteria note is saved" do
      open_step("valuating")
      investment.update!(review_result: result)

      patch url, params: { editor: "feasibility",
                           budget_investment: { feasibility: "feasible",
                                                valuator_explanation: "<p>New note</p>" }},
                 headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(investment.reload).to have_attributes(review_result: result,
                                                    valuator_explanation: "<p>New note</p>")
    end

    it "is locked before the valuating step" do
      open_step("reviewing")
      save_result

      expect(investment.reload.review_result).to be_nil
      expect(result_form).to have_css("button[disabled], input[type=submit][disabled]", visible: :all)
    end

    it "stays open after the valuating step and where the budget shows no money" do
      open_step("balloting")
      budget.update_column(:hide_money, true)
      save_result

      expect(investment.reload.review_result).to eq result
      expect(result_form).to have_no_css("button[disabled], input[type=submit][disabled]", visible: :all)
    end
  end

  describe "a valuator on the review form" do
    let(:valuator) { create(:valuator) }

    before do
      Budget::ValuatorAssignment.create!(valuator: valuator, investment: investment)
      login_as(valuator.user)
    end

    def save_result
      patch adm_valuation_investment_path(investment), params: { budget_investment: { review_result: result }}
    end

    def form_page
      get edit_adm_valuation_investment_path(investment)
      expect(response).to have_http_status(:ok)
      Capybara.string(response.body)
    end

    it "saves the result in the valuating step without touching the criteria note" do
      open_step("valuating")

      expect(form_page).to have_css("[name='budget_investment[review_result]']", visible: :all)
      expect { save_result }.not_to have_enqueued_mail

      expect(response).to redirect_to(edit_adm_valuation_investment_path(investment))
      expect(investment.reload).to have_attributes(review_result: result,
                                                   valuator_explanation: "<p>Meets the criteria</p>")
    end

    it "shows the locked criteria note as text and not as markup" do
      open_step("valuating")

      note = form_page.find("[role=group][aria-labelledby=budget_investment_valuator_explanation_label]")

      expect(note).to have_css("p", exact_text: "Meets the criteria")
      expect(form_page).to have_no_css("[name='budget_investment[valuator_explanation]']", visible: :all)
    end

    it "offers the editor for the criteria note while the criteria are checked" do
      open_step("reviewing")

      expect(form_page).to have_css("textarea[name='budget_investment[valuator_explanation]']" \
                                    "[data-controller='ckeditor']", visible: :all)
    end

    it "is neither shown nor saved while the criteria are checked" do
      open_step("reviewing")

      expect(form_page).to have_no_css("[name='budget_investment[review_result]']", visible: :all)
      save_result

      expect(investment.reload.review_result).to be_nil
    end

    it "is refused for a proposal of somebody else" do
      open_step("valuating")
      login_as(create(:valuator).user)
      save_result

      expect(investment.reload.review_result).to be_nil
    end
  end
end
