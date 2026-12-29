require "rails_helper"

# The administration explains twice what became of a proposal: when it checks the criteria and when
# it has reviewed the proposal. Citizens read both, neither text replaces the other.
describe "The review result of a budget investment", type: :system do
  let(:investment) do
    create(:budget_investment, title: "Fruit trees", feasibility: "feasible", valuation_finished: true,
                               valuator_explanation: "<p>Meets every criterion.</p>")
  end
  let(:budget) { investment.budget }
  let(:section_title) { I18n.t("adm.projekts.budget_investments.administer.review_result_title") }
  let(:result_title) { I18n.t("custom.budgets.investments.show.review_result") }

  before do
    budget.update_column(:published, true)
    budget.phases.where.not(kind: "valuating").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "valuating").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, "valuating")
  end

  def write_result(text)
    editor = find(".ck-editor__editable")
    editor.click
    editor.send_keys(text)
    find("button[type=submit]").click
  end

  def expect_both_texts
    visit budget_investment_path(budget, investment)

    within(".dt-detail-answer.-success") do
      find("summary").click
      expect(page).to have_content("Meets every criterion.")
    end
    within(".dt-detail-answer.-neutral") do
      expect(page).to have_content(result_title)
      expect(page).to have_no_content("Can be built in spring.")
      find("summary").click
      expect(page).to have_content("Can be built in spring.")
    end
  end

  it "is written by staff on the page of the proposal and read next to the criteria note" do
    login_as(create(:administrator).user)
    visit adm_projekts_phase_budget_investment_path(budget.projekt_phase, investment)

    find(".adm-admin-phase__header", text: section_title).click
    within(".adm-admin-phase[open]") { write_result("Can be built in spring.") }

    expect(page).to have_css(".adm-admin-phase[open]", text: I18n.t("adm.attribute.update.success"))
    expect_both_texts
  end

  it "is written by the valuator on the review form" do
    valuator = create(:valuator)
    Budget::ValuatorAssignment.create!(valuator: valuator, investment: investment)
    login_as(valuator.user)
    visit edit_adm_valuation_investment_path(investment)

    within("form:has(#budget_investment_review_result)") { write_result("Can be built in spring.") }

    expect(page).to have_content(I18n.t("adm.valuation.investments.notice.updated"))
    expect_both_texts
  end
end
