require "rails_helper"

describe Resources::PillsComponent, type: :component do
  it "shows the sentiment of a proposal in its colour" do
    proposal = create(:proposal)
    sentiment = Sentiment.create!(projekt_phase: proposal.projekt_phase, name: "Idea", color: "#2e7d32")
    proposal.update_column(:sentiment_id, sentiment.id)

    render_inline(described_class.new(resource: proposal.reload))

    expect(page).to have_css(".resource-item--pills .resource-item--sentiment-pill[style*='#2e7d32']", text: "Idea")
  end

  it "renders nothing for an entry without pills" do
    component = described_class.new(resource: create(:proposal))

    expect(component.any?).to be false
    render_inline(component)
    expect(page).not_to have_css(".resource-item--pills")
  end

  it "shows the status of a report with its symbol" do
    status = create(:deficiency_report_status, title: "Done", color: "#2e7d32", icon: "check")
    report = create(:deficiency_report, status: status)

    render_inline(described_class.new(resource: report))

    expect(page).to have_css(".resource-item--pill:not(.-dot)[style*='--dt-pill-symbol: #2e7d32']", text: "Done")
    expect(page).to have_css(".resource-item--pill i.fas.fa-check[aria-hidden='true']")
  end

  it "shows a dot where the status of a report has no symbol" do
    report = create(:deficiency_report, status: create(:deficiency_report_status, title: "New"))

    render_inline(described_class.new(resource: report))

    expect(page).to have_css(".resource-item--pill.-dot", text: "New")
  end

  it "says how long a running idea still runs" do
    idea = create(:idea, :accepted)
    allow(idea).to receive(:status).and_return("active")
    allow(idea).to receive(:remaining_days).and_return(4)

    render_inline(described_class.new(resource: idea))

    expect(page).to have_css(".resource-item--pill i.far.fa-clock[aria-hidden='true']")
    expect(page).to have_css(".resource-item--pill", text: I18n.t("custom.shared.dates.days_left", count: 4))
  end

  it "says when an offer was updated" do
    offer = create(:offer)
    offer.update_columns(updated_at: Time.zone.local(2026, 3, 5, 12))

    render_inline(described_class.new(resource: offer))

    expect(page).to have_css(".resource-item--pill", count: 1)
    expect(page).to have_css(".resource-item--pill",
                             text: I18n.t("custom.offers.index.updated_on", date: "05.03.2026"))
  end

  it "says that an offer is paused instead of its date" do
    offer = create(:offer)
    offer.suspend!

    render_inline(described_class.new(resource: offer.reload))

    expect(page).to have_css(".resource-item--pill", count: 1)
    expect(page).to have_css(".resource-item--pill i.fas.fa-eye-slash[aria-hidden='true']")
    expect(page).to have_css(".resource-item--pill", text: I18n.t("custom.offers.index.suspended_label"))
  end

  it "shows no pill for an offer that is not saved yet" do
    expect(described_class.new(resource: build(:offer)).any?).to be false
  end

  it "says when a municipal plan was updated, by its content and else by its creation" do
    plan = create(:municipal_plan)
    plan.update_columns(created_at: Time.zone.local(2026, 2, 3, 10), content_updated_at: Date.new(2026, 3, 14))

    render_inline(described_class.new(resource: plan))

    expect(page).to have_css(".resource-item--pill",
                             text: I18n.t("custom.municipal_plans.index.updated_on", date: "14.03.2026"))

    plan.update_columns(content_updated_at: nil)
    render_inline(described_class.new(resource: plan.reload))

    expect(page).to have_css(".resource-item--pill",
                             text: I18n.t("custom.municipal_plans.index.updated_on", date: "03.02.2026"))
  end

  it "leaves the status of a budget investment away when asked to, and keeps the sentiment" do
    investment = create(:budget_investment, feasibility: "unfeasible", valuation_finished: true, valuator_explanation: "Too dear")
    sentiment = Sentiment.create!(projekt_phase: investment.budget.projekt_phase, name: "Idea", color: "#2e7d32")
    investment.update_column(:sentiment_id, sentiment.id)
    investment.reload

    expect(described_class.new(resource: investment).budget_status_key).to eq :unfeasible

    render_inline(described_class.new(resource: investment))
    expect(page).to have_css(".resource-item--pill.-dot")

    render_inline(described_class.new(resource: investment, status: false))
    expect(page).to have_no_css(".resource-item--pill")
    expect(page).to have_css(".resource-item--sentiment-pill", text: "Idea")
  end
end
