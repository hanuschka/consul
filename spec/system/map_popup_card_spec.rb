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
    let(:support) { "#{popup} .map-popup-card--vote button[data-side='up']" }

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
        expect(page).to have_css(".map-popup-card--eyebrow", text: /#{Regexp.escape(proposal.projekt.name)}/i)
        expect(page).to have_css(".map-popup-card--footer.-shared .map-popup-card--more",
                                 text: I18n.t("custom.map.popup.more_short"))
        expect(page).not_to have_css("img")
      end
    end

    # Without an image a low band with the pattern of the tiles stands in its place.
    it "wears a low band where the image is missing" do
      open_popup

      expect(page).to have_css("#{popup} .map-popup-card--content.-with-band > .map-popup-card--media.-placeholder")
      expect(page).not_to have_css("#{popup} .map-popup-card--content.-with-image")

      band = page.evaluate_script(<<~JS)
        (function() {
          var media = document.querySelector(".leaflet-popup .map-popup-card--media.-placeholder");
          var close = document.querySelector(".leaflet-popup .leaflet-popup-close-button").getBoundingClientRect();
          var box = media.getBoundingClientRect();

          return { height: Math.round(box.height), pattern: getComputedStyle(media, "::before").content !== "none",
                   close_on_band: close.top >= box.top && close.bottom <= box.bottom };
        })()
      JS

      expect(band).to eq("height" => 52, "pattern" => true, "close_on_band" => true)
    end

    it "names its close button in the page language" do
      open_popup

      label = I18n.t("custom.map.popup.close")
      expect(page).to have_css("#{popup} .leaflet-popup-close-button[aria-label='#{label}'][title='#{label}']")
    end

    it "shows the labels and the sentiment of the proposal" do
      label = ProjektLabel.create!(projekt_phase: projekt_phase, name: "Traffic", color: "#e65100", icon: "bicycle")
      sentiment = Sentiment.create!(projekt_phase: projekt_phase, name: "Agreement", color: "#2e7d32")
      projekt_phase.settings.find_by!(key: "feature.form.labels").update!(value: "active")
      proposal.update!(projekt_labels: [label], sentiment: sentiment)

      open_popup

      within("#{popup} .map-popup-card--chips") do
        expect(page).to have_css(".map-popup-card--chip.-topic", text: "Traffic")
        expect(page).to have_css(".map-popup-card--chip.-sentiment", text: "Agreement")
      end
    end

    # The calm form of the card: the facts stand below a line, and a frame or a filled
    # ground belongs to what can be clicked only.
    it "sets the facts apart by a line, names the author without a picture " \
       "and keeps the pointer to the page and the close button plain" do
      label = ProjektLabel.create!(projekt_phase: projekt_phase, name: "Traffic", color: "#e65100", icon: "bicycle")
      projekt_phase.settings.find_by!(key: "feature.form.labels").update!(value: "active")
      proposal.update!(projekt_labels: [label])

      open_popup

      expect(page).to have_css("#{popup} .map-popup-card--author", text: proposal.author_name)
      expect(page).not_to have_css("#{popup} .map-popup-card--author :is(img, [aria-hidden])", visible: :all)

      look = page.evaluate_script(<<~JS)
        (function() {
          var popup = document.querySelector(".leaflet-popup.map-popup-card");
          var style = function(selector) { return getComputedStyle(popup.querySelector(selector)); };
          var clear = function(colour) { return colour === "rgba(0, 0, 0, 0)" || colour === "transparent"; };

          return {
            line_above_chips: style(".map-popup-card--chips").borderTopWidth,
            line_above_author: style(".map-popup-card--author").borderTopWidth,
            more_is_text: clear(style(".map-popup-card--more").backgroundColor),
            close_is_plain: clear(style(".leaflet-popup-close-button").backgroundColor)
          };
        })()
      JS

      expect(look).to eq("line_above_chips" => "1px", "line_above_author" => "0px",
                         "more_is_text" => true, "close_is_plain" => true)
    end

    it "shows the image of the proposal above the title" do
      image = proposal.build_image(user: proposal.author, title: "Bench")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)

      open_popup

      expect(page).to have_css("#{popup}.-with-image img.map-popup-card--image[alt='']", visible: :all)
    end

    it "supports the proposal from the card and takes the support back" do
      user = create(:user, :verified)
      login_as(user)
      open_popup

      expect(page).to have_css("#{support}[aria-pressed='false']")

      find(support).click

      expect(page).to have_css("#{support}[aria-pressed='true']")
      expect(user.voted_up_for?(proposal.reload)).to be true

      find(support).click

      expect(page).to have_css("#{support}[aria-pressed='false']")
      expect(Vote.where(voter: user).count).to eq 0
    end

    it "tells a visitor over the card why supporting is not possible, and goes back to the card" do
      open_popup

      find(support).click

      within("#{popup} .map-popup-card--layer") do
        expect(page).to have_css("a[href*='#{new_user_session_path}']")
      end
      expect(page.evaluate_script("document.activeElement.className")).to eq "map-popup-card--layer"

      find("#{popup} .map-popup-card--layer-back").click

      expect(page).not_to have_css(".map-popup-card--layer")
      expect(page).to have_css("#{popup} a.map-popup-card--title")
      expect(Vote.count).to eq 0
    end

    it "closes when its marker is clicked a second time" do
      open_popup
      expect(page).to have_css(popup)

      find("#proposals_map .leaflet-marker-icon").click

      expect(page).not_to have_css(popup)
    end

    context "on a narrow map" do
      before { page.driver.browser.manage.window.resize_to(390, 844) }

      after { page.driver.browser.manage.window.resize_to(1280, 1024) }

      it "lies as a sheet at the bottom of the map instead of covering it" do
        open_popup

        within("#proposals_map .map-popup-dock") do
          expect(page).to have_css("a.map-popup-card--title[href^='/proposals/#{proposal.id}']")
          expect(page).to have_css(".map-popup-card--vote button[data-side='up']")
        end
        expect(page).not_to have_css(".leaflet-popup")
        expect(page).to have_css("#proposals_map .leaflet-marker-icon.-popup-open")

        find(".map-popup-dock--close[aria-label='#{I18n.t("custom.map.popup.close")}']").click

        expect(page).not_to have_css(".map-popup-dock")
        expect(page).not_to have_css(".leaflet-marker-icon.-popup-open")
      end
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

    it "is the same card, linked to the plan, with its place and a named close button" do
      visit municipal_plans_path

      find(".js-municipal-plans-map-container .leaflet-marker-icon").click

      within(".js-municipal-plans-map-container #{popup}") do
        expect(page).to have_css("a.map-popup-card--title[href$='#{municipal_plan_path(plan)}']",
                                 exact_text: "Square <b>redesign</b>")
        expect(page).to have_css(".map-popup-card--rows", text: "Lobeda")
        expect(page).to have_css(".map-popup-card--footer:not(.-shared) .map-popup-card--more",
                                 text: I18n.t("custom.map.popup.more"))
        label = I18n.t("custom.map.popup.close")
        expect(page).to have_css(".leaflet-popup-close-button[aria-label='#{label}']")
      end
    end

    it "closes on Escape, from its marker and from inside the card" do
      visit municipal_plans_path

      marker = find(".js-municipal-plans-map-container .leaflet-marker-icon")
      marker.click
      expect(page).to have_css(popup)

      marker.send_keys(:escape)
      expect(page).not_to have_css(popup)

      marker.send_keys(:enter)
      expect(page).to have_css("#{popup} a.map-popup-card--title:focus")

      find("#{popup} a.map-popup-card--title").send_keys(:escape)
      expect(page).not_to have_css(popup)
      expect(page).to have_css(".js-municipal-plans-map-container .leaflet-marker-icon:focus")
    end
  end
end
