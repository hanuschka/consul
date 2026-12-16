require "rails_helper"

describe MapLayer do
  def layer(provider, **attributes)
    MapLayer.create!({ name: "Karte", protocol: "regular", base: true, provider: provider,
                       attribution: "&copy; OpenStreetMap contributors" }.merge(attributes))
  end

  describe ".for_mappable" do
    let!(:projekt) { create(:projekt) }

    before { MapLayer.default.destroy_all }

    it "appends the global base layers to a projekt that only has overlays" do
      overlay = create(:map_layer, :overlay, mappable: projekt)
      global_base = create(:map_layer)
      create(:map_layer, :overlay)

      expect(MapLayer.for_mappable(projekt)).to eq [overlay, global_base]
    end

    it "gives a projekt without layers the global base layers" do
      global_base = create(:map_layer)

      expect(MapLayer.for_mappable(projekt)).to eq [global_base]
    end

    it "appends the global base layers oldest first, whatever order the database returns them in" do
      older_base = create(:map_layer)
      newer_base = create(:map_layer)
      older_base.update!(name: "Renamed")

      expect(MapLayer.for_mappable(projekt)).to eq [older_base, newer_base]
    end

    it "leaves a projekt with its own base layer alone" do
      own_base = create(:map_layer, mappable: projekt)
      create(:map_layer)

      expect(MapLayer.for_mappable(projekt)).to eq [own_base]
    end

    it "skips the global base layers when told to" do
      overlay = create(:map_layer, :overlay, mappable: projekt)
      create(:map_layer)

      expect(MapLayer.for_mappable(projekt, with_global_base: false)).to eq [overlay]
    end

    it "adds nothing when no global base layer is configured" do
      overlay = create(:map_layer, :overlay, mappable: projekt)

      expect(MapLayer.for_mappable(projekt)).to eq [overlay]
    end

    it "falls back to every global layer for a mappable without layers of its own" do
      global_base = create(:map_layer)
      global_overlay = create(:map_layer, :overlay)

      expect(MapLayer.for_mappable(nil)).to match_array [global_base, global_overlay]
    end
  end

  describe "the standard map picture" do
    it "is the same, with the same fallback, as for the maps in the browser" do
      script = Rails.root.join("app/assets/javascripts/config/map_tiles.js").read
      joined = script.gsub(/"\s*\+\s*"/, "").gsub('\"', '"')

      [MapLayer::STANDARD_TILES, MapLayer::FALLBACK_TILES].each do |tiles|
        expect(joined).to include(%(provider: "#{tiles[:provider]}"))
        expect(joined).to include(%(attribution: "#{tiles[:attribution]}"))
      end
    end
  end

  describe ".change_regular_osm_to_standard_tiles" do
    it "changes every way the regular OpenStreetMap picture has been entered" do
      entered = ["https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
                 "http://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
                 "//{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
                 " https://tile.openstreetmap.org/{z}/{x}/{y}.png "].map { |provider| layer(provider) }

      expect(MapLayer.change_regular_osm_to_standard_tiles).to eq 4

      entered.each do |map_layer|
        expect(map_layer.reload).to be_standard_tiles
        expect(map_layer.attribution).to eq MapLayer::STANDARD_TILES[:attribution]
        expect(map_layer.name).to eq "Karte"
        expect(map_layer).to be_base
      end
    end

    it "changes the layers of projects, of phases and the default ones alike" do
      phase = create(:proposal).projekt_phase
      layers = [layer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"),
                layer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", mappable: phase),
                layer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", mappable: phase.projekt)]

      MapLayer.change_regular_osm_to_standard_tiles

      expect(layers.map(&:reload)).to all(be_standard_tiles)
    end

    it "leaves the layers of every other server as they are" do
      own = layer("https://tiles.example.org/{z}/{x}/{y}.png", attribution: "&copy; Stadt Musterstadt")
      german = layer("https://{s}.tile.openstreetmap.de/{z}/{x}/{y}.png")
      wms = layer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", protocol: "wms")

      expect(MapLayer.change_regular_osm_to_standard_tiles).to eq 0

      expect(own.reload.attributes.slice("provider", "attribution")).to eq(
        "provider" => "https://tiles.example.org/{z}/{x}/{y}.png", "attribution" => "&copy; Stadt Musterstadt"
      )
      expect(german.reload.provider).to eq "https://{s}.tile.openstreetmap.de/{z}/{x}/{y}.png"
      expect(wms.reload.provider).to eq "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
    end

    it "changes nothing when run a second time" do
      layer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png")

      MapLayer.change_regular_osm_to_standard_tiles

      expect(MapLayer.change_regular_osm_to_standard_tiles).to eq 0
    end
  end
end
