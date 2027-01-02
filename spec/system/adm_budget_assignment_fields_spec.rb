require "rails_helper"

describe "Assignment fields of a budget in /adm", type: :system do
  let(:investment) { create(:budget_investment) }
  let(:budget) { investment.budget }
  let(:projekt_phase) { budget.projekt_phase }
  let(:remove) { I18n.t("adm.projekts.budget_assignment_fields.value_fields.remove") }

  before { login_as(create(:administrator).user) }

  # The buttons carry an icon whose name is part of their text.
  def press(text)
    find("main button, .kern-container button", text: text, match: :first).click
  end

  it "creates a field with two values and assigns one of them" do
    visit new_adm_projekts_phase_budget_assignment_field_path(projekt_phase)

    fill_in I18n.t("adm.projekts.budget_assignment_fields.form.name_label"), with: "Department"
    fill_in I18n.t("adm.projekts.budget_assignment_fields.value_fields.name"), with: "Parks"
    press I18n.t("adm.projekts.budget_assignment_fields.form.add_value")
    all("[data-nested-field] input[type='text']").last.fill_in with: "Roads"
    press I18n.t("shared.create")

    expect(page).to have_css "#assignment-fields td", text: "Parks, Roads"

    visit adm_projekts_phase_budget_investment_path(projekt_phase, investment)
    select "Roads", from: "Department"
    within("form[action$='/field_assignments']") { find("[type='submit']").click }

    expect(page).to have_select "Department", selected: "Roads"
    expect(page).to have_content I18n.t("adm.attribute.update.success")
    expect(investment.reload.field_assignments.first.value.name).to eq "Roads"
  end

  it "asks before a used value is removed and keeps it when the question is declined" do
    field = create(:budget_assignment_field, budget: budget, value_names: %w[Parks])
    investment.update_field_assignments({ field.id.to_s => field.values.first.id.to_s })
    visit edit_adm_projekts_phase_budget_assignment_field_path(projekt_phase, field)

    dismiss_confirm(/1/) { click_button remove }
    expect(page).to have_field with: "Parks"

    accept_confirm(/1/) { click_button remove }
    expect(page).to have_no_field with: "Parks"
    press I18n.t("shared.submit")

    expect(page).to have_css "#assignment-fields"
    expect(field.reload.values).to be_empty
    expect(investment.reload.field_assignments).to be_empty
  end

  it "opens the filter of a column at the far right inside the window and filters by the value" do
    field = create(:budget_assignment_field, budget: budget, name: "Department", value_names: %w[Parks Roads])
    investment.update_field_assignments({ field.id.to_s => field.values.first.id.to_s })
    other = create(:budget_investment, heading: investment.heading)
    visit budget_investments_adm_projekts_phase_path(projekt_phase)

    column = find("th[data-field='assignment_field_#{field.id}']")
    column.find("[data-action='table-header#toggleFilterMenu']", text: "filter_list").click
    menu = column.find("fieldset")
    inside = evaluate_script("(function(e) { var r = e.getBoundingClientRect(); return r.left >= 0 && " \
                             "r.right <= window.innerWidth && r.bottom <= window.innerHeight " \
                             "})(arguments[0])", menu)
    expect(inside).to be true

    menu.check "Parks"
    menu.find("[data-action*='applyFilter'].kern-btn").click

    expect(page).to have_no_content other.title
    expect(page).to have_content investment.title
  end
end
