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
end
