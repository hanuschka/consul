require "rails_helper"

describe Proposals::TableComponent, type: :component do
  let(:proposal) { create(:proposal, title: "Mehr Bänke am See") }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  def heads
    page.all(".resources-table--head").map { |head| head.text.squish }
  end

  def column(key)
    I18n.t("custom.list_views.columns.#{key}")
  end

  it "names the entries for screen readers and links the title in the head of its row" do
    render_inline(described_class.new(proposals: [proposal]))

    expect(page).to have_css("table.resources-table--table[role=table] caption.show-for-sr",
                             text: I18n.t("custom.list_views.captions.proposals"))
    expect(page).to have_css("th[scope=row][role=rowheader] a.resources-table--title[href*='/proposals/']",
                             text: "Mehr Bänke am See")
  end

  it "shows contribution, topic, date and support, and reads the head of the button out only" do
    render_inline(described_class.new(proposals: [proposal]))

    columns = %w[contribution topic submitted support].map { |key| column(key) }

    expect(heads).to eq columns + [I18n.t("custom.list_views.table_action")]
    expect(page).to have_css(".resources-table--head.-action .show-for-sr")
  end

  it "adds the kind only where a proposal has a sentiment" do
    sentiment = Sentiment.create!(projekt_phase: proposal.projekt_phase, name: "Idee", color: "#2e7d32")
    proposal.update_column(:sentiment_id, sentiment.id)

    render_inline(described_class.new(proposals: [proposal.reload]))

    expect(heads).to include I18n.t("custom.list_views.columns.kind")
    expect(page).to have_css(".resources-table--cell.-kind .resources-table--status[style*='#2e7d32']",
                             text: "Idee")
  end

  it "sorts by a column only where the list offers its order, and marks the sorted one" do
    with_request_url "/proposals" do
      render_inline(described_class.new(proposals: [proposal], orders: %w[created_at votes_up],
                                        current_order: "created_at"))
    end

    expect(page).to have_css(".resources-table--head.-submitted[aria-sort=descending] .resources-table--sort")
    expect(page).to have_css(".resources-table--head.-submitted .fa-sort-down")
    expect(page).to have_css(".resources-table--head.-support .resources-table--sort[href*='order=votes_up']")
    expect(page).not_to have_css(".resources-table--head.-title a")
    expect(page).to have_css(".resources-table--cell.-submitted.-sorted")
  end

  it "tells the phone which cells stand right of the title and below it" do
    render_inline(described_class.new(proposals: [proposal]))

    expect(page).to have_css(".resources-table--cell.-support.-phone-value")
    expect(page).to have_css(".resources-table--cell.-topic.-phone-meta.-phone-meta-1")
    expect(page).to have_css(".resources-table--cell.-submitted.-phone-meta.-phone-meta-2")
    expect(page).to have_css(".resources-table--cell.-action.-phone-action.resources-table--action")
  end

  it "renders nothing without proposals" do
    render_inline(described_class.new(proposals: []))

    expect(page).not_to have_css(".resources-table")
  end
end
