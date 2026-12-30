require "rails_helper"

describe "Changing values in the list of budget proposals", type: :system do
  let(:budget) { create(:budget, :with_heading) }
  let(:projekt_phase) { budget.projekt_phase }
  let!(:investment) { create(:budget_investment, heading: budget.heading, title: "Benches by the pond") }
  let!(:other) { create(:budget_investment, heading: budget.heading, title: "Trees in the yard") }
  let!(:department) do
    create(:budget_assignment_field, budget: budget, name: "Department", value_names: %w[Parks Roads])
  end

  before do
    budget.phases.where.not(kind: "valuating").update_all(enabled: false)
    budget.phases.where(kind: "valuating").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    login_as(create(:administrator).user)
    page.current_window.resize_to(1400, 900)
    visit budget_investments_adm_projekts_phase_path(projekt_phase)
  end

  after { page.current_window.resize_to(1200, 800) }

  def pencil(part)
    "#budget_investment_#{investment.id} a.adm-table-people__edit[href*='part=#{part}']"
  end

  def save_dialog
    find("dialog[open] button[type=submit]").click
    expect(page).to have_no_css "dialog[open]"
  end

  it "changes the criteria with an explanation, links included, and returns to the pencil" do
    find(pencil("feasibility"), match: :first).click

    within("dialog[open]") do
      expect(page).to have_content investment.title
      expect(page).to have_no_css ".ck-editor"
      choose "budget_investment_feasibility_feasible"
      find(".ck-editor__editable").click
      expect(page).to have_css ".ck-body-wrapper", visible: :all
      find(".ck-editor__editable").send_keys("Fits the park")
    end
    save_dialog

    expect(page).to have_css "#feasibility_value_budget_investment_#{investment.id}",
                             text: Budget::Investment.human_attribute_name("feasibility_feasible")
    expect(investment.reload.valuator_explanation).to include "Fits the park"
    expect(page.evaluate_script("document.activeElement.className")).to include "adm-table-people__edit"
  end

  it "sets an assignment field for the ticked proposals" do
    find("thead input.adm-table-select").check
    find(".adm-selection-bar .kern-btn--secondary").click
    within("dialog[open]") { select "Roads", from: "Department" }
    save_dialog

    [investment, other].each do |proposal|
      expect(page).to have_css "#assignment_field_#{department.id}_value_budget_investment_#{proposal.id}",
                               text: "Roads"
    end
    expect(page).to have_no_css ".adm-selection-bar"
  end
end
