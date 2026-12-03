require "rails_helper"

describe "Popup of a point-of-interest pin on the /adm map", type: :system do
  let(:phase) { create(:point_of_interest_phase) }
  let(:category) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
  end

  before { login_as(create(:administrator).user) }

  # The map starts at the centre of the default map, so the pin goes there.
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

  it "shows title, category, address and text of the pin" do
    create_pin(title: "Rats-Apotheke <b>Markt</b>", address: "Markt 2, 07743 Jena",
               description: "Am Tresen fragen.", created_by_staff: true)

    visit map_resources_overview_adm_projekts_phase_path(phase)
    find(".leaflet-marker-icon").click

    within(".leaflet-popup") do
      expect(page).to have_css("h5", exact_text: "Rats-Apotheke <b>Markt</b>")
      expect(page).to have_content "Wickelort"
      expect(page).to have_content "Markt 2, 07743 Jena"
      expect(page).to have_content "Am Tresen fragen."
      expect(page).not_to have_css("img")
    end
  end

  it "uses the category as heading for a pin without title" do
    create_pin(description: "Bank im Schatten")

    visit map_resources_overview_adm_projekts_phase_path(phase)
    find(".leaflet-marker-icon").click

    within(".leaflet-popup") do
      expect(page).to have_css("h5", exact_text: "Wickelort")
      expect(page).to have_content "Bank im Schatten"
    end
  end
end
