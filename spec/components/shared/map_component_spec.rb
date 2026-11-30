require "rails_helper"

describe Shared::MapComponent, type: :component do
  it "carries the texts of the marker popups" do
    render_inline(Shared::MapComponent.new(process: "proposals"))

    map = page.find("#proposals_map")

    expect(map["data-popup-more-label"]).to eq I18n.t("custom.map.popup.more")
    expect(map["data-popup-close-label"]).to eq I18n.t("custom.map.popup.close")
  end
end
