require "rails_helper"

# The tables of the modules on the base table (Resources::List::TableComponent): the columns
# the click page decided on, the button holders the answers of the server find, the phone.
describe "The tables of the modules", type: :component do
  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  def heads
    page.all(".resources-table--head").map { |head| head.text.squish }
  end

  def column(key)
    I18n.t("custom.list_views.columns.#{key}")
  end

  describe DeficiencyReports::TableComponent do
    let(:status) { create(:deficiency_report_status, title: "In Arbeit", color: "#c77700") }
    let(:report) { create(:deficiency_report, title: "Schlagloch", status: status) }

    it "puts the status straight after the title, in its colour, and on a phone right of the title" do
      Setting["deficiency_reports.allow_voting"] = false

      render_inline(described_class.new(resources: [report]))

      expect(heads.first(2)).to eq [column(:report), column(:status)]
      expect(page).to have_css(".resources-table--cell.-status.-phone-value .resources-table--status",
                               text: "In Arbeit")
      expect(page).to have_css(".resources-table--status[style*='#c77700']")
    end

    it "shows the rating and its buttons only where reports can be rated" do
      Setting["deficiency_reports.allow_voting"] = false
      render_inline(described_class.new(resources: [report]))
      expect(heads).not_to include column(:rating)

      Setting["deficiency_reports.allow_voting"] = true
      render_inline(described_class.new(resources: [report]))
      expect(heads).to include column(:rating)
      holder = "#{ActionView::RecordIdentifier.dom_id(report)}_votes"
      expect(page).to have_css(".resources-table--action ##{holder}")
    end
  end

  describe Budgets::Investments::TableComponent do
    let(:investment) { create(:budget_investment, title: "Wasserspielplatz") }

    it "follows the phase: the review also where all investments share their step" do
      submitted = create(:budget_investment, budget: create(:budget, :accepting_now))
      render_inline(described_class.new(investments: [submitted, submitted]))

      expect(heads.first(2)).to eq [column(:proposal), column(:review)]
      expect(page).to have_css(".resources-table--cell.-review.-phone-meta-1")

      render_inline(described_class.new(investments: [submitted], show_status: false))

      expect(heads).not_to include column(:review)

      render_inline(described_class.new(investments: [investment]))

      expect(heads).not_to include column(:review)
    end
  end

  describe Ideas::TableComponent do
    let(:idea) { create(:idea, title: "Trinkbrunnen") }

    it "shows idea, runtime, support and the support button of the tile" do
      render_inline(described_class.new(resources: [idea]))

      expect(heads).to include(column(:idea), column(:runtime), column(:support))
      expect(page).to have_css(".resources-table--cell.-support.-phone-value")
      expect(page).to have_css(".resources-table--action .supports-container.js-support-holder")
    end

    it "names the cell of the support, so the answer of a support can draw it again" do
      idea.update!(cached_votes_up: 4)
      render_inline(described_class.new(resources: [idea]))

      expect(page).to have_css("td##{described_class.cell_id(idea, :support)}.-support")

      render_inline(described_class.new(resources: [idea], only: :support))

      expect(page).not_to have_css("table")
      expect(page).to have_text("4")
    end
  end

  describe Polls::TableComponent do
    let(:poll) { create(:poll, name: "Name für den Spielplatz") }

    it "shows poll, project, period, state and a button" do
      render_inline(described_class.new(resources: [poll]))

      expect(heads.first(4)).to eq [column(:poll), column(:projekt), column(:period), column(:state)]
      expect(page).to have_css(".resources-table--cell.-state.-phone-value .resources-table--status")
      expect(page).to have_css(".resources-table--action a.dt-card-action")
    end
  end

  describe Projekts::TableComponent do
    let(:projekt) { create(:projekt) }

    it "shows project, state and end, without a button" do
      render_inline(described_class.new(resources: [projekt]))

      expect(heads).to include(column(:projekt), column(:state), column(:ends))
      expect(page).not_to have_css(".resources-table--action")
      expect(page).to have_css(".resources-table--cell.-state.-phone-value")
    end
  end
end
