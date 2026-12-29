require "rails_helper"

describe "The band of the review on the page of an investment", type: :request do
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

  it "leaves the band away where it would only repeat the pill" do
    open_step("valuating")

    page = html

    expect(page).to have_css(".resource-item--pill", text: I18n.t("custom.budgets.investments.statuses.card.feasible"))
    expect(page).to have_no_css(".callout, .dt-notice, .dt-detail-answer")
  end

  it "shows the band below the image where the administration explains its review, without the pill" do
    open_step("valuating")
    investment.update_columns(valuator_explanation: "<p>Fits into the plans of the park.</p>")

    page = html

    expect(page).to have_css(".dt-detail-sheet .dt-detail-hero + .dt-detail-answer.-success")
    expect(page).to have_css(".dt-detail-answer--title", text: ActionController::Base.helpers.strip_tags(I18n.t("custom.budgets.investments.investment.feasible_html")))
    expect(page).to have_css(".dt-detail-answer details summary",
                             text: I18n.t("custom.budgets.investments.show.read_feasibility_explanation"))
    expect(page).to have_css(".dt-detail-answer--text", text: "Fits into the plans of the park.", visible: :all)
    expect(page).to have_no_css(".dt-detail-pills .resource-item--pill",
                                text: I18n.t("custom.budgets.investments.statuses.card.feasible"))
    expect(page).to have_no_css(".dt-notice")
  end

  it "shows the band where the price is out, without the price in it, with nothing to open" do
    open_step("publishing_prices")

    page = html

    expect(page).to have_css(".dt-detail-answer .dt-detail-answer--title")
    expect(page).to have_no_css(".dt-detail-answer", text: investment.formatted_price)
    expect(page).to have_no_css(".dt-detail-answer details")
  end

  it "names the changes of the administration in the band" do
    open_step("valuating")
    investment.update_columns(feasibility: "feasible_with_changes",
                              valuator_explanation: "<p>Five benches instead of ten.</p>")

    page = html

    expect(page).to have_css(".dt-detail-answer.-success .dt-detail-answer--title strong")
    expect(page).to have_css(".dt-detail-answer--label",
                             text: I18n.t("custom.budgets.investments.show.changes_explanation"), visible: :all)
  end

  it "shows a refusal in the tone of an error" do
    open_step("valuating")
    investment.update_columns(feasibility: "unfeasible", valuator_explanation: "<p>Not our land.</p>")

    expect(html).to have_css(".dt-detail-answer.-error", text: "Not our land.")
  end

  describe "the review result" do
    let(:title) { I18n.t("custom.budgets.investments.show.review_result") }

    before { open_step("valuating") }

    it "stands below the note of the criteria check, each with its own text and heading" do
      investment.update!(valuator_explanation: "<p>Fits into the plans of the park.</p>",
                         review_result: "<p>Can be built <a href='https://example.org'>in spring</a>.</p>" \
                                        "<ul><li>Oak</li></ul>")

      page = html
      note, result = page.all(".dt-detail-answer").to_a

      expect(page).to have_css(".dt-detail-hero + .dt-detail-answer.-success + .dt-detail-answer.-neutral")
      expect(note).to have_css(".dt-detail-answer--text", text: "Fits into the plans of the park.",
                                                          visible: :all)
      expect(note).to have_no_css(".dt-detail-answer--text", text: "Can be built", visible: :all)
      expect(result).to have_css(".dt-detail-answer--title", text: title)
      expect(result).to have_css(".dt-detail-answer--text a[href='https://example.org']", visible: :all)
      expect(result).to have_css(".dt-detail-answer--text li", text: "Oak", visible: :all)
      expect(note[:"aria-labelledby"]).not_to eq result[:"aria-labelledby"]
      expect(page).to have_css("##{result[:"aria-labelledby"]}", text: title, count: 1)
    end

    it "is left away without a text, the note of the criteria check stays as it was" do
      investment.update!(valuator_explanation: "<p>Fits into the plans of the park.</p>",
                         review_result: "<p>&nbsp;</p>")

      page = html

      expect(page).to have_css(".dt-detail-answer", count: 1)
      expect(page).to have_css(".dt-detail-answer--text", text: "Fits into the plans of the park.",
                                                          visible: :all)
      expect(page).to have_no_content(title)
    end

    it "stands alone where the pill says the outcome of the criteria check, and keeps the pill" do
      investment.update!(review_result: "<p>Can be built in spring.</p>")

      page = html

      expect(page).to have_css(".dt-detail-answer", count: 1)
      expect(page).to have_css(".dt-detail-answer.-neutral", text: title)
      pill = I18n.t("custom.budgets.investments.statuses.card.feasible")
      expect(page).to have_css(".resource-item--pill", text: pill)
    end

    it "never lets a script through" do
      investment.update_columns(review_result: "<p>Fine</p><script>alert(1)</script>")

      expect(html.find(".dt-detail-answer")).to have_no_css("script", visible: :all)
    end
  end
end
