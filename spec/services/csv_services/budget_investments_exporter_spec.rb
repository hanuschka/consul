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
end
