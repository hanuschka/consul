require "rails_helper"

describe "A valuator keeps the state of a proposal up to date", type: :system do
  let(:investment) { create(:budget_investment, title: "Benches by the pond") }
  let(:valuator) { create(:valuator) }
  let(:values) { "#field_values_budget_investment_#{investment.id}" }

  before do
    set_setting("process.budgets", "true")
    create(:budget_assignment_field, budget: investment.budget, name: "Progress",
                                     value_names: %w[Started Waiting], editable_by_valuators: true)
    investment.valuators << valuator
    login_as(valuator.user)
  end

  it "in the list, in the dialog, and returns to the pencil" do
    visit adm_valuation_root_path
    find("#budget_investment_#{investment.id} a.adm-table-people__edit").click
    within("dialog[open]") do
      expect(page).to have_content investment.title
      select "Waiting", from: "Progress"
      find("button[type=submit]").click
    end

    expect(page).to have_no_css "dialog[open]"
    expect(page).to have_css values, text: "Waiting"
    expect(page.evaluate_script("document.activeElement.className")).to include "adm-table-people__edit"
  end

  it "on the page of the proposal" do
    visit edit_adm_valuation_investment_path(investment)
    within("#field_values_card_budget_investment_#{investment.id}") do
      select "Started", from: "Progress"
      find("button[type=submit]").click
      expect(page).to have_css ".input-success-message"
    end

    visit adm_valuation_root_path
    expect(page).to have_css values, text: "Started"
  end
end
