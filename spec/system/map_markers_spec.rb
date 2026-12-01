require "rails_helper"

describe "Markers on the maps", type: :system do
  def point_at(latitude, longitude)
    { type: "FeatureCollection",
      features: [{ type: "Feature", geometry: { type: "Point", coordinates: [longitude, latitude] },
                   properties: {} }] }
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  describe "on the offers overview" do
    let(:map) { ".js-offers-map-container" }

    def create_offer_at(title, latitude, longitude)
      create(:offer, title: title).create_map_location!(
        latitude: latitude, longitude: longitude, zoom: 12, skip_masterportal_geocoding: true,
        features: point_at(latitude, longitude)
      )
    end

    before do
      Setting["process.offers"] = "active"
      create_offer_at("Lesecafé", 50.9000, 11.6000)
      create_offer_at("Sprachcafé", 50.9003, 11.6005)
      create_offer_at("Chor", 50.9500, 11.7000)
    end

    it "shows an offer as a round dot and bundles offers that lie close together" do
      visit offers_path

      expect(page).to have_css("#{map} .marker-cluster", exact_text: "2", count: 1)
      expect(page).to have_css("#{map} .map-marker .map-icon", count: 1)
    end

    it "takes a bundle apart on a click, so each of its offers can be opened" do
      visit offers_path

      find("#{map} .marker-cluster").click

      expect(page).not_to have_css("#{map} .marker-cluster")
      expect(page).to have_css("#{map} .map-marker [aria-label='Lesecafé']")
      expect(page).to have_css("#{map} .map-marker [aria-label='Sprachcafé']")
    end
  end

  describe "on the Vorhabenliste" do
    let(:map) { ".js-municipal-plans-map-container" }
    let(:area) do
      { "type" => "FeatureCollection", "features" => [{
        "type" => "Feature", "properties" => {},
        "geometry" => {
          "type" => "Polygon",
          "coordinates" => [[[11.58, 50.92], [11.60, 50.92], [11.60, 50.94], [11.58, 50.94], [11.58, 50.92]]]
        }
      }] }
    end
    let(:district) { create(:registered_address_district, name: "Lobeda") }

    def create_plan_at(title, latitude, longitude)
      plan = build(:municipal_plan, :published, title: title)
      plan.map_location = build(:map_location, mappable: plan, latitude: latitude, longitude: longitude, zoom: 14,
                                               features: point_at(latitude, longitude))
      plan.district_assignments.build(district: district)
      plan.save!
    end

    before do
      Setting["process.municipal_plans"] = "active"
      create(:map_location, mappable: district, features: area)
      create_plan_at("Square", 50.9300, 11.5900)
      create_plan_at("Playground", 50.9302, 11.5903)
    end

    it "bundles plans that lie close together" do
      visit municipal_plans_path

      expect(page).to have_css("#{map} .marker-cluster", exact_text: "2", count: 1)
      expect(page).not_to have_css("#{map} .map-marker")
    end
  end

  describe "on a form" do
    before do
      create(:offer_category, :offer_type, name: "Kurs")
      create(:offer_category, :social_area, name: "Nord")
      login_as(create(:administrator).user)
    end

    it "shows the marker a person places as the same round dot, without a tip" do
      visit new_offer_path
      expect(page).to have_css(".offer-form .leaflet-pm-toolbar .leaflet-buttons-control-button", minimum: 1)

      find(".offer-form .map_location").click(x: 80, y: 80)

      expect(page).to have_css(".offer-form .leaflet-marker-pane .map-marker .map-icon")
      expect(page).not_to have_css(".offer-form .leaflet-marker-pane .-pin")
    end

    it "gives a placed marker the colour and symbol of the chosen category" do
      create(:deficiency_report_category, name: "Streetlight", color: "#e30613", icon: "lightbulb")
      set_setting("process.deficiency_reports", "active")

      visit new_deficiency_report_path
      find("#deficiency_report_deficiency_report_category_id").select("Streetlight")
      find("[data-map]").click

      marker = ".deficiency-report-form .leaflet-marker-pane .map-marker .map-icon.icon-lightbulb"
      expect(page).to have_css(marker)
      expect(page.evaluate_script("getComputedStyle(document.querySelector('#{marker}')).backgroundColor"))
        .to eq "rgb(227, 6, 19)"
      expect(page.evaluate_script("getComputedStyle(document.querySelector('#{marker}'), '::before').content"))
        .not_to eq "none"
    end
  end
end
