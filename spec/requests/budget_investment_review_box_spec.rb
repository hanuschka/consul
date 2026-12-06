require "rails_helper"

describe "The box of the review on the page of an investment", type: :request do
  let(:investment) do
    create(:budget_investment, feasibility: "feasible", valuation_finished: true, selected: true, price: 9_000)
  end
  let(:budget) { investment.budget }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    budget.update_column(:published, true)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def html
    get budget_investment_path(budget, investment)
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  it "leaves the box away where it would only repeat the pill" do
    open_step("valuating")

    page = html

    expect(page).to have_css(".resource-item--pill", text: I18n.t("custom.budgets.investments.statuses.card.feasible"))
    expect(page).to have_no_css(".callout, .dt-notice")
  end

  it "keeps the box where the administration explains its review" do
    open_step("valuating")
    investment.update_columns(valuator_explanation: "<p>Fits into the plans of the park.</p>")

    expect(html).to have_css(".dt-notice.-success", text: "Fits into the plans of the park.")
  end

  it "keeps the box where it names the price" do
    open_step("publishing_prices")

    expect(html).to have_css(".dt-notice.-success", text: investment.formatted_price)
  end
end
