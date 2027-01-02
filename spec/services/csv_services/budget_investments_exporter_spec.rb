require "rails_helper"

describe CsvServices::BudgetInvestmentsExporter do
  def rows
    CSV.parse(described_class.new(Budget::Investment.all, "example.org").call, headers: true, col_sep: ";")
  end

  it "has the criteria note and the review result in columns of their own, the new one last" do
    create(:budget_investment, valuator_explanation: "Meets the criteria",
                               review_result: "<p>Built in spring</p>")

    expect(rows.headers.last).to eq Budget::Investment.human_attribute_name(:review_result)
    expect(rows.first["Beanstandungskriterium"]).to eq "Meets the criteria"
    expect(rows.first.fields.last).to eq "Built in spring"
  end

  it "leaves the column empty without a review result" do
    create(:budget_investment)

    expect(rows.first.fields.last).to be_blank
  end

  it "names the administrator, the reviewers and the reviewer groups" do
    administrator = create(:administrator, description: "Office for parks")
    investment = create(:budget_investment, administrator: administrator)
    investment.valuators << create(:valuator, description: "=Anna")
    investment.valuator_groups << ValuatorGroup.create!(name: "Building office")

    row = rows.first

    expect(row[I18n.t("adm.projekts.budget_investments.people.administrator")]).to eq "Office for parks"
    expect(row[I18n.t("adm.projekts.budget_investments.people.valuators")]).to eq "^Anna"
    expect(row[I18n.t("adm.projekts.budget_investments.people.valuator_groups")]).to eq "Building office"
  end

  it "adds one column per assignment field at the end, empty where nothing is assigned" do
    assigned = create(:budget_investment)
    create(:budget_investment, heading: assigned.heading)
    field = create(:budget_assignment_field, budget: assigned.budget, name: "Department",
                                             value_names: ["=Parks"])
    assigned.update_field_assignments({ field.id.to_s => field.values.first.id.to_s })

    expect(rows.headers.last(2)).to eq [Budget::Investment.human_attribute_name(:review_result), "Department"]
    expect(rows.map { |row| row["Department"].to_s }).to contain_exactly("", "^Parks")
  end
end
