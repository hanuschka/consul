require "rails_helper"

describe "Popup of a marker on a map of the public site", type: :system do
  let(:popup) { ".leaflet-popup.map-popup-card" }

  def point_at(latitude, longitude)
    { "type" => "FeatureCollection", "features" => [{
      "type" => "Feature", "properties" => {},
      "geometry" => { "type" => "Point", "coordinates" => [longitude, latitude] }
    }] }
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  describe "of a proposal" do
    let(:projekt_phase) do
      create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
        phase.projekt.update!(activated: true)
      end
    end
    let(:proposal) { create(:proposal, projekt_phase: projekt_phase, title: "Bench <b>by the</b> river") }

    # The map of all proposals starts at the centre of the default map, so the pin goes there.
    before do
      default_map = MapLocation.default
      latitude = (default_map.latitude || Setting["map.latitude"]).to_f
      longitude = (default_map.longitude || Setting["map.longitude"]).to_f

      create(:map_location, mappable: proposal, latitude: latitude, longitude: longitude, zoom: 15,
                            features: point_at(latitude, longitude))
    end

    def open_popup
      visit proposals_path

      find("#proposals_map .leaflet-marker-icon").click
    end

    it "is a card that links to the proposal and shows its title as typed" do
      open_popup

      within(popup) do
        expect(page).to have_css("a.map-popup-card--title[href^='/proposals/#{proposal.id}']",
                                 exact_text: "Bench <b>by the</b> river")
        expect(page).not_to have_css(".map-popup-card--title b")
        expect(page).to have_css(".map-popup-card--more", text: I18n.t("custom.map.popup.more"))
        expect(page).not_to have_css("img")
      end
    end

    it "names its close button in the page language" do
      open_popup

      label = I18n.t("custom.map.popup.close")
      expect(page).to have_css("#{popup} .leaflet-popup-close-button[aria-label='#{label}'][title='#{label}']")
    end

    it "shows the labels and the sentiment of the proposal" do
      label = ProjektLabel.create!(projekt_phase: projekt_phase, name: "Traffic", color: "#e65100", icon: "bicycle")
      sentiment = Sentiment.create!(projekt_phase: projekt_phase, name: "Agreement", color: "#2e7d32")
      proposal.update!(projekt_labels: [label], sentiment: sentiment)

      open_popup

      within("#{popup} .map-popup-card--tags") do
        expect(page).to have_css(".projekt-label", text: "Traffic")
        expect(page).to have_css(".sentiment", text: "Agreement")
      end
    end

    it "shows the image of the proposal above the title" do
      image = proposal.build_image(user: proposal.author, title: "Bench")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)

      open_popup

      expect(page).to have_css("#{popup}.-with-image img.map-popup-card--image[alt='']", visible: :all)
    end
  end

  describe "of a plan on the Vorhabenliste" do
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
    let!(:plan) do
      plan = build(:municipal_plan, :published, title: "Square <b>redesign</b>")
      plan.map_location = build(:map_location, mappable: plan, latitude: 50.93, longitude: 11.59, zoom: 14,
                                               features: point_at(50.93, 11.59))
      plan.district_assignments.build(district: district)
      plan.save!
      plan
    end

    before do
      Setting["process.municipal_plans"] = "active"
      create(:map_location, mappable: district, features: area)
    end

    it "is the same card, linked to the plan and with a named close button" do
      visit municipal_plans_path

      find(".js-municipal-plans-map-container .leaflet-marker-icon").click

      within(".js-municipal-plans-map-container #{popup}") do
        expect(page).to have_css("a.map-popup-card--title[href$='#{municipal_plan_path(plan)}']",
                                 exact_text: "Square <b>redesign</b>")
        expect(page).to have_css(".map-popup-card--more",
                                 text: I18n.t("custom.municipal_plans.index.overview_map.to_plan"))
        label = I18n.t("custom.municipal_plans.index.overview_map.close_popup")
        expect(page).to have_css(".leaflet-popup-close-button[aria-label='#{label}']")
      end
    end
  end
end
