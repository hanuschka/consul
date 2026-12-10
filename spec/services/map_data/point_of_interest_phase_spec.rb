require "rails_helper"

describe MapData::PointOfInterestPhase do
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: create(:projekt), active: true,
                                                start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let(:still) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Stillort",
                                           color: "#b5446e", icon: "heart")
  end
  let(:wickel) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
  end

  def create_pin(category:, properties: {})
    geometry = { "type" => "Point", "coordinates" => [11.5892, 50.9271] }
    features = { "type" => "FeatureCollection",
                 "features" => [{ "type" => "Feature", "properties" => properties, "geometry" => geometry }] }

    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), created_by_staff: true, projekt_point_of_interest_category: category,
      map_location_attributes: { latitude: 50.9271, longitude: 11.5892, zoom: 15, features: features }
    )
  end

  def properties_by_pin(collection)
    collection[:features].to_h { |feature| [feature["properties"]["id"], feature["properties"]] }
  end

  it "styles a pin without stored style by its category" do
    pin = create_pin(category: still)

    properties = properties_by_pin(MapData::PointOfInterestPhase.call(projekt_phase: phase))[pin.id]

    expect(properties).to include("feature_color" => "#b5446e", "feature_icon_name" => "heart",
                                  "feature_category_name" => "Stillort")
  end

  it "uses the current category over a style stored when the pin was set" do
    pin = create_pin(category: wickel,
                     properties: { "feature_color" => "#b5446e", "feature_icon_name" => "heart" })

    properties = properties_by_pin(MapData::PointOfInterestPhase.call(projekt_phase: phase))[pin.id]

    expect(properties).to include("feature_color" => "#004a83", "feature_icon_name" => "baby")
  end

  it "takes the uploaded icon of the current category over an icon URL stored with the pin" do
    still.update!(icon_image: fixture_file_upload("poi_category_icon.svg", "image/svg+xml"))
    still_pin = create_pin(category: still)
    wickel_pin = create_pin(category: wickel, properties: { "feature_icon_url" => "/blobs/replaced-icon" })

    properties = properties_by_pin(MapData::PointOfInterestPhase.call(projekt_phase: phase))

    expect(properties[still_pin.id]["feature_icon_url"]).to eq still.icon_image_path
    expect(properties[wickel_pin.id]["feature_icon_url"]).to be_nil
  end

  it "filters by the category of the pin, not by its stored icon" do
    still_pin = create_pin(category: still)
    wickel_pin = create_pin(category: wickel, properties: { "feature_icon_name" => "heart" })

    collection = MapData::PointOfInterestPhase.call(projekt_phase: phase, category_ids: [still.id.to_s])

    expect(properties_by_pin(collection).keys).to eq [still_pin.id]
    expect(properties_by_pin(collection).keys).not_to include(wickel_pin.id)
  end

  it "keeps the stored style of a pin without category and filters it by that icon" do
    pin = create_pin(category: nil,
                     properties: { "feature_color" => "#123456", "feature_icon_name" => "heart" })
    create_pin(category: wickel)

    collection = MapData::PointOfInterestPhase.call(projekt_phase: phase, category_ids: [still.id.to_s])

    expect(properties_by_pin(collection).keys).to eq [pin.id]
    expect(properties_by_pin(collection)[pin.id]).to include("feature_color" => "#123456")
  end

  describe "ratings" do
    def enable(key)
      phase.settings.find_by!(key: key).update!(value: "active")
    end

    def properties_of(pin)
      collection = MapData::PointOfInterestPhase.call(projekt_phase: ProjektPhase.find(phase.id))
      properties_by_pin(collection)[pin.id]
    end

    it "carries no counts while ratings are off" do
      pin = create_pin(category: still)

      expect(properties_of(pin).keys).not_to include("rating_up", "rating_down")
    end

    it "carries both counts when ratings are on" do
      enable("feature.general.pin_ratings")
      pin = create_pin(category: still)
      2.times { pin.rate!(create(:user), "up") }
      pin.rate!(create(:user), "down")

      expect(properties_of(pin)).to include("rating_up" => 2, "rating_down" => 1)
    end

    it "carries no thumbs down when only thumbs up is offered" do
      enable("feature.general.pin_ratings")
      pin = create_pin(category: still)
      pin.rate!(create(:user), "down")
      enable("feature.general.pin_ratings_up_only")

      expect(properties_of(pin)).to include("rating_up" => 0)
      expect(properties_of(pin)).not_to have_key("rating_down")
    end
  end
end
