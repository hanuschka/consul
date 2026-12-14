require "rails_helper"

describe MapLocations::CardImageService, :map_card_image do
  let(:proposal) { create(:proposal) }
  let(:pin) do
    {
      "type" => "FeatureCollection",
      "features" => [{
        "type" => "Feature",
        "properties" => {},
        "geometry" => { "type" => "Point", "coordinates" => [11.5755, 48.1372] }
      }]
    }
  end
  let(:map_location) { create(:map_location, mappable: proposal, features: pin) }
  let(:tile) do
    Tempfile.create(["tile", ".png"]) do |file|
      MiniMagick::Tool::Convert.new do |convert|
        convert.size "256x256"
        convert << "xc:#88aa88"
        convert << file.path
      end

      File.binread(file.path)
    end
  end
  let(:requested) { [] }
  let(:success) { true }
  let(:down) { [] }
  let(:unreachable) { [] }
  let(:connection) { instance_double(Faraday::Connection) }
  let(:standard_credit) { "© OpenStreetMap contributors, Tiles: Humanitarian OSM Team, hosted by OSM France" }

  before do
    allow(MapLocations::CardImageJob).to receive(:perform_later)
    allow(Faraday).to receive(:new).and_return(connection)
    allow(connection).to receive(:get) do |url|
      requested << url

      raise Faraday::ConnectionFailed, "execution expired" if unreachable.any? { |host| url.include?(host) }

      delivered = success && down.none? { |host| url.include?(host) }

      instance_double(Faraday::Response, success?: delivered, body: tile,
                                         headers: { "content-type" => "image/png" })
    end
  end

  def image_size
    image = MiniMagick::Image.read(map_location.reload.card_image.download)

    [image.width, image.height]
  end

  it "puts the tiles around the place together into the image of the card" do
    expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

    expect(requested.size).to be_between(6, 12)
    expect(requested).to all(match(%r{\Ahttps://[abc]\.tile\.openstreetmap\.fr/hot/16/\d+/\d+\.png\z}))
    expect(requested).to include("https://a.tile.openstreetmap.fr/hot/16/34875/22743.png")
    expect(map_location.reload.card_image).to be_attached
    expect(map_location.card_image.content_type).to eq "image/jpeg"
    expect(image_size).to eq [590, 355]
    expect(map_location.card_image.metadata["attribution"]).to eq standard_credit
  end

  it "keeps the credit with its links and nothing else for the line below a list of cards" do
    MapLocations::CardImageService.call(map_location: map_location)

    html = map_location.reload.card_image.metadata["attribution_html"]

    expect(html).to include '<a href="https://www.openstreetmap.org/copyright"'
    expect(ActionController::Base.helpers.strip_tags(html)).to eq standard_credit
    expect(html).not_to match(/<(?!\/?a[\s>])/)
  end

  context "when the server of the standard map picture does not deliver" do
    let(:down) { ["tile.openstreetmap.fr"] }

    it "draws the crop from the regular OpenStreetMap tiles and names only their provider" do
      expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

      expect(requested.count { |url| url.include?("tile.openstreetmap.fr") }).to eq 1
      expect(requested).to include("https://a.tile.openstreetmap.org/16/34875/22743.png")
      expect(image_size).to eq [590, 355]
      expect(map_location.reload.card_image.metadata["attribution"]).to eq "© OpenStreetMap contributors"
    end

    it "does the same for a project whose base layer is the standard map picture" do
      MapLayer.create!(name: "Karte", mappable: proposal.projekt_phase, protocol: "regular", base: true,
                       provider: MapLayer::STANDARD_TILES[:provider],
                       attribution: "&copy; OpenStreetMap, Humanitarian")

      expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

      expect(requested).to include("https://a.tile.openstreetmap.org/16/34875/22743.png")
      expect(map_location.reload.card_image.metadata["attribution"]).to eq "© OpenStreetMap contributors"
    end
  end

  context "when the server of the standard map picture cannot be reached" do
    let(:unreachable) { ["tile.openstreetmap.fr"] }

    it "draws the crop from the regular OpenStreetMap tiles" do
      expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

      expect(requested.count { |url| url.include?("tile.openstreetmap.fr") }).to eq 1
      expect(map_location.reload.card_image.metadata["attribution"]).to eq "© OpenStreetMap contributors"
    end
  end

  context "when the tile server a project has set up for itself does not deliver" do
    let(:down) { ["tiles.example.org"] }

    it "leaves the card without a map instead of showing another map" do
      MapLayer.create!(name: "Stadtplan", mappable: proposal.projekt_phase, protocol: "regular", base: true,
                       provider: "https://tiles.example.org/{z}/{x}/{y}.png")

      expect(MapLocations::CardImageService.call(map_location: map_location)).to be false

      expect(requested).to all(include("tiles.example.org"))
      expect(map_location.reload.card_image).not_to be_attached
    end
  end

  it "centres the crop on the middle of a drawn shape" do
    pin["features"].first["geometry"] = {
      "type" => "Polygon",
      "coordinates" => [[[11.5745, 48.1362], [11.5765, 48.1362], [11.5765, 48.1382], [11.5745, 48.1382],
                         [11.5745, 48.1362]]]
    }

    MapLocations::CardImageService.call(map_location: map_location)

    expect(requested).to include("https://a.tile.openstreetmap.fr/hot/16/34875/22743.png")
  end

  it "takes the tiles from the base layer of the phase and names its provider" do
    MapLayer.create!(name: "Stadtplan", mappable: proposal.projekt_phase, protocol: "regular", base: true,
                     provider: "https://tiles.example.org/{z}/{x}/{y}.png",
                     attribution: '&copy; <a href="https://example.org">Stadt Musterstadt</a>')

    MapLocations::CardImageService.call(map_location: map_location)

    expect(requested).to all(match(%r{\Ahttps://tiles\.example\.org/16/\d+/\d+\.png\z}))
    expect(map_location.reload.card_image.metadata["attribution"]).to eq "© Stadt Musterstadt"
  end

  it "takes the default tiles for an entry that hangs off no phase" do
    place = create(:map_location, mappable: create(:idea), features: pin)

    expect(MapLocations::CardImageService.call(map_location: place)).to be true

    expect(requested).to all(match(%r{\Ahttps://[abc]\.tile\.openstreetmap\.fr/hot/16/\d+/\d+\.png\z}))
    expect(place.reload.card_image.metadata["attribution"]).to eq standard_credit
  end

  it "asks a WMS for one picture of the whole crop" do
    MapLayer.create!(name: "Stadtplan", mappable: proposal.projekt_phase, protocol: "wms", base: true,
                     provider: "https://geo.example.org/wms", layer_names: "stadtplan", transparent: false)

    MapLocations::CardImageService.call(map_location: map_location)

    expect(requested.size).to eq 1

    query = Rack::Utils.parse_query(URI(requested.first).query)
    west, south, east, north = query["bbox"].split(",").map(&:to_f)

    expect(query).to include("request" => "GetMap", "layers" => "stadtplan", "srs" => "EPSG:3857",
                             "width" => "590", "height" => "355", "format" => "image/jpeg")
    expect((east - west) / (north - south)).to be_within(0.001).of(590.0 / 355)
    expect(image_size).to eq [590, 355]
  end

  context "when a tile cannot be loaded" do
    let(:success) { false }

    it "leaves the card without a map" do
      expect(MapLocations::CardImageService.call(map_location: map_location)).to be false

      expect(map_location.reload.card_image).not_to be_attached
    end

    it "removes the map of the place the proposal had before" do
      map_location.card_image.attach(io: StringIO.new(tile), filename: "old.png", content_type: "image/png")

      MapLocations::CardImageService.call(map_location: map_location)

      expect(map_location.reload.card_image).not_to be_attached
    end
  end

  it "asks no tile server when the proposal has no place" do
    map_location.update!(features: { "type" => "FeatureCollection", "features" => [] })

    expect(MapLocations::CardImageService.call(map_location: map_location)).to be false
    expect(requested).to be_empty
  end

  it "builds no image for a map in three dimensions" do
    map_location.update!(rendering_library: :virtualcity)

    expect(MapLocations::CardImageService.call(map_location: map_location)).to be false
    expect(requested).to be_empty
  end

  context "when the place lies on a Mapbox map" do
    let(:style) { "mapbox://styles/townhall/streets123" }
    let(:mapbox_credit) { "© Mapbox © OpenStreetMap" }

    before do
      map_location.update!(rendering_library: :mapbox)
      allow(ExternalApiKey).to receive(:mapbox_public_token).and_return("pk.public")
      allow(Rails.application.secrets).to receive(:dig).and_call_original
      allow(Rails.application.secrets).to receive(:dig).with(:mapbox, :style_id).and_return(style)
    end

    # Regression: a card with a place and no photo showed only its pattern on an
    # instance with Mapbox maps, the crop was built for Leaflet maps alone.
    it "asks Mapbox for one picture of the whole crop in the style of the instance" do
      expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

      expect(requested).to eq [
        "https://api.mapbox.com/styles/v1/townhall/streets123/static/11.5755,48.1372,15,0,0/590x355" \
        "?access_token=pk.public&attribution=false"
      ]
      expect(map_location.reload.card_image).to be_attached
      expect(image_size).to eq [590, 355]
      expect(map_location.card_image.metadata["attribution"]).to eq mapbox_credit
      expect(map_location.card_image.metadata["attribution_html"])
        .to include '<a href="https://www.mapbox.com/about/maps/"'
    end

    it "takes the style the map of the phase is set to" do
      create(:map_location, mappable: proposal.projekt_phase, rendering_library: :mapbox,
                            mapbox_style_id: "mapbox://styles/townhall/phase456")

      MapLocations::CardImageService.call(map_location: map_location)

      expect(requested.first).to include "/styles/v1/townhall/phase456/static/"
    end

    context "when Mapbox does not deliver" do
      let(:down) { ["api.mapbox.com"] }

      it "draws the crop from the standard map picture" do
        expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

        expect(requested.count { |url| url.include?("api.mapbox.com") }).to eq 1
        expect(requested).to include("https://a.tile.openstreetmap.fr/hot/16/34875/22743.png")
        expect(map_location.reload.card_image.metadata["attribution"]).to eq standard_credit
      end
    end

    it "draws the crop from the standard map picture where no style is set" do
      allow(Rails.application.secrets).to receive(:dig).with(:mapbox, :style_id).and_return(nil)

      expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

      expect(requested).to all(include("tile.openstreetmap.fr"))
    end

    it "does the same where the instance has no key for Mapbox" do
      allow(ExternalApiKey).to receive(:mapbox_public_token).and_return(nil)

      expect(MapLocations::CardImageService.call(map_location: map_location)).to be true

      expect(requested).to all(include("tile.openstreetmap.fr"))
    end
  end
end
