require "rails_helper"

describe Shared::MapComponent, type: :component do
  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  let!(:projekt) { create(:projekt) }

  def layer_names
    render_inline(described_class.new(mappable: projekt))

    value = page.find("[data-layers-data]", visible: :all)["data-layers-data"]
    JSON.parse(value).map { |layer| layer["name"] }
  end

  before { MapLayer.default.destroy_all }

  it "draws the global base layer under a projekt map that only has an overlay" do
    create(:map_layer, :overlay, mappable: projekt, name: "City overlay")
    create(:map_layer, name: "Aerial")

    expect(layer_names).to eq ["City overlay", "Aerial"]
  end

  it "leaves a Mapbox map on its own style" do
    projekt.map_location.update!(rendering_library: :mapbox)
    create(:map_layer, :overlay, mappable: projekt, name: "City overlay")
    create(:map_layer, name: "Aerial")

    expect(layer_names).to eq ["City overlay"]
  end

  it "keeps a projekt's own base layer" do
    create(:map_layer, mappable: projekt, name: "Own base")
    create(:map_layer, name: "Aerial")

    expect(layer_names).to eq ["Own base"]
  end

  it "carries the texts of the marker popups" do
    render_inline(Shared::MapComponent.new(process: "proposals"))

    map = page.find("#proposals_map")

    expect(map["data-popup-more-label"]).to eq I18n.t("custom.map.popup.more")
    expect(map["data-popup-close-label"]).to eq I18n.t("custom.map.popup.close")
  end

  it "names the button of the larger view in both states" do
    render_inline(Shared::MapComponent.new(process: "proposals"))

    map = page.find("#proposals_map")

    expect(map["data-expand-label"]).to eq I18n.t("custom.map.expand")
    expect(map["data-collapse-label"]).to eq I18n.t("custom.map.collapse")
  end

  it "keeps a map for reading out of reach of keyboard and screen reader" do
    render_inline(Shared::MapComponent.new(process: "proposals"))

    expect(page).to have_css(".map-accessibility-hidden[aria-hidden='true'] #proposals_map[role='application']")
    expect(page).not_to have_css("[data-keyboard-controls]")
  end

  it "leaves the buttons of the map within reach where a page asks for it" do
    render_inline(Shared::MapComponent.new(process: "proposals", keyboard_controls: true))

    expect(page).to have_css("p.show-for-sr", text: I18n.t("custom.map.not_accessible_note_listing"))
    expect(page).to have_css(".map-accessibility-hidden:not([aria-hidden]) " \
                             "#proposals_map[role='group'][data-keyboard-controls='true']")
  end

  it "never asks for keyboard buttons on a map somebody draws on" do
    render_inline(Shared::MapComponent.new(process: "proposals", editable: true, keyboard_controls: true))

    expect(page).to have_css("#proposals_map[role='application']")
    expect(page).not_to have_css("[data-keyboard-controls]")
  end

  it "tells only a map somebody draws on how the keyboard sets the marker, in the polite form" do
    render_inline(Shared::MapComponent.new(process: "proposals", editable: true))

    map = page.find("#proposals_map")

    expect(map["data-place-by-keyboard-label"]).to eq I18n.t("custom.map.place_by_keyboard")
    expect(map["data-marker-placed-label"]).to eq I18n.t("custom.map.marker_placed")
    expect(I18n.t("custom.map.place_by_keyboard", locale: :de)).to start_with "Verschieben Sie"

    render_inline(Shared::MapComponent.new(process: "proposals"))

    expect(page).not_to have_css("[data-place-by-keyboard-label], [data-marker-placed-label]")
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

  describe "the address search" do
    it "asks the own address table where there is one" do
      create(:geocoding_address)

      render_inline(Shared::MapComponent.new(process: "proposals"))

      expect(page.find("#proposals_map")["data-address-search-url"]).to eq "/geocoding/addresses"
    end

    it "leaves the search as it is without addresses" do
      render_inline(Shared::MapComponent.new(process: "proposals"))

      expect(page).not_to have_css("[data-address-search-url]")
    end

    it "gives no address table to a map of another library" do
      create(:geocoding_address)

      render_inline(Shared::MapComponent.new(process: "proposals", rendering_library: "mapbox"))

      expect(page).not_to have_css("[data-address-search-url]")
    end
  end
end
