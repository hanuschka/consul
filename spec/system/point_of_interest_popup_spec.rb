require "rails_helper"

describe "Popup of a point-of-interest pin", type: :system do
  let(:popup) { ".leaflet-popup.map-popup-card" }
  let(:projekt) { create(:projekt, activated: true) }
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: projekt, active: true,
                                                start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let(:category) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  # The map of the phase starts at the centre of the default map, so the pin goes there.
  def create_pin(**attributes)
    default_map = MapLocation.default
    latitude = (default_map.latitude || Setting["map.latitude"]).to_f
    longitude = (default_map.longitude || Setting["map.longitude"]).to_f
    geometry = { "type" => "Point", "coordinates" => [longitude, latitude] }
    point = { "type" => "FeatureCollection",
              "features" => [{ "type" => "Feature", "properties" => {}, "geometry" => geometry }] }

    phase.projekt_point_of_interest_pins.create!(
      { author: create(:user), projekt_point_of_interest_category: category,
        map_location_attributes: { latitude: latitude, longitude: longitude, zoom: 15, features: point }}
        .merge(attributes)
    )
  end

  def open_popup
    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)

    find(".resources-list--map .leaflet-marker-icon").click
  end

  it "shows title, category, address and the whole description of a staff pin, with the band in place of an image" do
    create_pin(title: "Rats-Apotheke <b>Markt</b>", address: "Markt 2, 07743 Jena",
               description: "Am Tresen fragen.", created_by_staff: true)

    open_popup

    within(popup) do
      expect(page).to have_css("span.map-popup-card--title", exact_text: "Rats-Apotheke <b>Markt</b>")
      expect(page).to have_css(".map-popup-card--eyebrow", text: /wickelort/i)
      expect(page).to have_css(".map-popup-card--eyebrow i.fa-baby", visible: :all)
      expect(page).to have_css(".map-popup-card--rows .map-popup-card--row", text: "Markt 2, 07743 Jena")
      expect(page).to have_css(".map-popup-card--text.-full", text: "Am Tresen fragen.")
      expect(page).not_to have_css("img")
      expect(page).to have_css(".map-popup-card--media.-placeholder")
      expect(page).not_to have_css(".map-popup-card--footer")
    end
  end

  it "calls a pin without a title by its category and shows the short text of a citizen pin" do
    create_pin(description: "Bank im Schatten")

    open_popup

    within(popup) do
      expect(page).to have_css(".map-popup-card--title", exact_text: "Wickelort")
      expect(page).to have_css(".map-popup-card--text", text: "Bank im Schatten")
      expect(page).not_to have_css(".map-popup-card--rows")
      expect(page).not_to have_css(".map-popup-card--eyebrow")
    end
  end
end
