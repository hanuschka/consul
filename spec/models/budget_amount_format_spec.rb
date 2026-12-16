require "rails_helper"

describe "The way a budget writes its money" do
  let(:budget) { create(:budget_phase, active: true).reload.budget }
  let(:investment) { create(:budget_investment, heading: budget.heading, price: 12_000) }

  it "writes the euro out behind the amount" do
    I18n.with_locale(:de) do
      expect(budget.formatted_amount(40_000)).to eq("40.000 Euro")
      expect(budget.formatted_amount(-500)).to eq("-500 Euro")
    end
  end

  it "groups the thousands as the language does" do
    expect(budget.formatted_amount(40_000)).to eq("40,000 Euro")
  end

  it "keeps the sign of another currency" do
    budget.update!(currency_symbol: "$")

    I18n.with_locale(:de) { expect(budget.formatted_amount(40_000)).to eq("40.000 $") }
  end

  it "writes the price of a proposal the same way" do
    I18n.with_locale(:de) do
      expect(investment.formatted_price).to eq("12.000 Euro")
      expect(budget.formatted_heading_price(budget.heading)).to eq(budget.formatted_amount(budget.heading.price))
    end
  end
end
