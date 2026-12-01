require "rails_helper"

describe Shared::MapComponent, type: :component do
  it "carries the texts of the marker popups" do
    render_inline(Shared::MapComponent.new(process: "proposals"))

    map = page.find("#proposals_map")

    expect(map["data-popup-more-label"]).to eq I18n.t("custom.map.popup.more")
    expect(map["data-popup-close-label"]).to eq I18n.t("custom.map.popup.close")
  end

  it "lists the map layers in the order they were created" do
    phase = create(:projekt_phase)
    layers = %w[Basis Hitze Schulen].map do |name|
      MapLayer.create!(name: name, mappable: phase, protocol: "regular", base: false,
                       provider: "https://tiles.example.org/{z}/{x}/{y}.png",
                       show_by_default: name != "Hitze")
    end
    allow(phase).to receive(:map_layers).and_return(layers.reverse)

    render_inline(Shared::MapComponent.new(mappable: phase))

    layers_data = JSON.parse(page.find("[data-layers-data]")["data-layers-data"])
    expect(layers_data.map { |layer| layer["name"] }).to eq %w[Basis Hitze Schulen]
  end
end
