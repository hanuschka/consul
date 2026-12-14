require "rails_helper"

describe Resources::List::MapPanelComponent, type: :component do
  let(:options) { { id: "phase-map-panel-1", cookie: "phase_map_collapsed" } }

  it "shows the map until the visitor hides it" do
    render_inline(described_class.new(**options)) { "map" }

    expect(page).to have_css("#phase-map-panel-1.list-map-panel.js-list-map-panel:not([hidden])", text: "map")
  end

  it "follows the choice the visitor made before" do
    with_request_url("/") do
      vc_test_request.cookies["phase_map_collapsed"] = "true"
      render_inline(described_class.new(**options)) { "map" }
    end

    expect(page).to have_css("#phase-map-panel-1[hidden]", visible: :all)
  end

  it "starts hidden where the page wants it so" do
    render_inline(described_class.new(**options, collapsed_by_default: true)) { "map" }

    expect(page).to have_css("#phase-map-panel-1[hidden]", visible: :all)
  end

  it "shows the map to a visitor who showed it, although the page wants it hidden" do
    with_request_url("/") do
      vc_test_request.cookies["phase_map_collapsed"] = "false"
      render_inline(described_class.new(**options, collapsed_by_default: true)) { "map" }
    end

    expect(page).to have_css("#phase-map-panel-1:not([hidden])")
  end

  it "ignores a cookie it did not write" do
    expect(described_class.collapsed?({ "phase_map_collapsed" => "yes" }, cookie: "phase_map_collapsed")).to be false
    expect(described_class.collapsed?({}, cookie: "phase_map_collapsed", collapsed_by_default: true)).to be true
  end
end
