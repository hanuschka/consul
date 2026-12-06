require "rails_helper"

describe DeficiencyReports::ListItemComponent, type: :component do
  let(:report) { create(:deficiency_report) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  def render_with(status)
    report.update_column(:deficiency_report_status_id, status&.id)
    render_inline(DeficiencyReports::ListItemComponent.new(deficiency_report: report.reload))
  end

  it "says below the name of the author when the report came in, not beside the project" do
    render_inline(DeficiencyReports::ListItemComponent.new(deficiency_report: report))

    expect(page).to have_css(".resource-item--author.-dated .resource-item--author-date time",
                             text: I18n.l(report.created_at, format: :date_only))
    expect(page).not_to have_css(".resource-item--date")
  end

  it "shows the status as a pill with its symbol in the colour of the status" do
    render_with(create(:deficiency_report_status, title: "In progress", color: "#b45309", icon: "wrench"))

    expect(page).to have_css(".resource-item--header .resource-item--pill[style*='#b45309'] .fa-wrench")
    expect(page).to have_css(".resource-item--pill", text: "In progress")
    expect(page).not_to have_css(".resource-item--pill.-dot")
    expect(page).not_to have_css(".deficiency-report-footer-status")
  end

  it "leads the column on the right of a row with the status, with or without a rating" do
    render_with(create(:deficiency_report_status, title: "In progress", color: "#b45309", icon: "wrench"))

    expect(page).to have_css("li.resource-item.-no-row-header")
    expect(page).to have_css(".resource-item--footer > .resource-item--row-status:first-child " \
                             ".resource-item--pill[style*='#b45309']", text: "In progress")
  end

  it "keeps no status line for a row where the report has no status" do
    render_with(nil)

    expect(page).not_to have_css(".resource-item--row-status")
  end

  it "gives a status without symbol a dot and sets no colour it does not have" do
    render_with(create(:deficiency_report_status, title: "Received", color: nil, icon: nil))

    expect(page).to have_css(".resource-item--pill.-dot", text: "Received")
    expect(page).not_to have_css(".resource-item--pill[style]")
  end

  it "renders no header for a report without status" do
    render_with(nil)

    expect(page).to have_css(".resource-item.deficiency_report-list-item")
    expect(page).not_to have_css(".resource-item--header")
  end

  def attach_map(map_location)
    map_location.card_image.attach(io: File.open(file_fixture("clippy.jpg")), filename: "map.jpg",
                                   content_type: "image/jpeg",
                                   metadata: { attribution: "© OpenStreetMap contributors" })
  end

  it "shows the map with the place of a report without photo, the marker by its category" do
    report.category.update!(color: "#b45309", icon: "wrench")
    attach_map(report.map_location)

    render_inline(DeficiencyReports::ListItemComponent.new(deficiency_report: report.reload))

    expect(page).to have_css(".resource-image.-map img.resource-image--main")
    expect(page).to have_css(".resource-image--map-pin .map-icon.icon-wrench[style*='#b45309']", visible: :all)
    expect(page).not_to have_css(".image-credit-label")
    expect(page).to have_css("li.resource-item[data-map-credit='© OpenStreetMap contributors']")
  end

  it "keeps the calm surface while the map of the place is not built yet" do
    render_inline(DeficiencyReports::ListItemComponent.new(deficiency_report: report))

    expect(page).not_to have_css(".resource-image.-map")
  end

  it "has no foot while rating is switched off" do
    render_inline(DeficiencyReports::ListItemComponent.new(deficiency_report: report))

    expect(page).not_to have_css(".resource-item--footer .supports")
  end

  it "offers the rating as two buttons in its foot where rating is switched on" do
    Setting["deficiency_reports.allow_voting"] = true

    render_inline(DeficiencyReports::ListItemComponent.new(deficiency_report: report))

    expect(page).to have_css(".resource-item--footer #deficiency_report_#{report.id}_votes.supports-container " \
                             ".supports.-counter.-rating .dt-rate-button", count: 2)
    expect(page).not_to have_css(".in-favor-against")
  end
end
