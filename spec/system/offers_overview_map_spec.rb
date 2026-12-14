require "rails_helper"

describe "Map on the offers overview", type: :system do
  let(:map) { ".js-offers-map-container" }

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    Setting["process.offers"] = "active"
    offer = create(:offer, title: "Lesecafé")
    offer.create_map_location!(
      latitude: 50.9, longitude: 11.6, zoom: 12, skip_masterportal_geocoding: true,
      features: { type: "FeatureCollection",
                  features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.6, 50.9] },
                               properties: {} }] }
    )
  end

  it "stays on the page without markers when the search matches no offer" do
    visit offers_path(search: "schwimmen")

    expect(page).to have_content(I18n.t("custom.empty_states.no_matches_text"))
    expect(page).to have_css("#{map}.leaflet-container")
    expect(page).not_to have_css("#{map} .leaflet-marker-icon")
  end

  it "opens a popup with a close button named in the page language" do
    visit offers_path

    find("#{map} .leaflet-marker-icon").click

    expect(page).to have_css("#{map} .leaflet-popup a.map-popup-card--title", text: "Lesecafé")
    expect(page).to have_css("#{map} .leaflet-popup .map-popup-card--eyebrow")
    label = I18n.t("custom.offers.index.overview_map.close_popup")
    expect(page).to have_css("#{map} .leaflet-popup-close-button[aria-label='#{label}'][title='#{label}']")
    expect(page).not_to have_css("#{map} .leaflet-popup img")
  end

  # Without an image the popup wears the low band with the pattern of the offers; where the
  # images of the offers are switched off, no card has a place for one and the band stays away.
  it "wears the low band in the popup of an offer without an image, none while images are off" do
    visit offers_path

    find("#{map} .leaflet-marker-icon").click

    expect(page).to have_css(
      "#{map} .leaflet-popup .map-popup-card--content.-offer.-with-band > .map-popup-card--media.-placeholder"
    )

    Setting["offers.images"] = nil
    visit offers_path

    find("#{map} .leaflet-marker-icon").click

    expect(page).to have_css("#{map} .leaflet-popup a.map-popup-card--title", text: "Lesecafé")
    expect(page).not_to have_css("#{map} .leaflet-popup .map-popup-card--media")
  end

  it "shows the image of an offer above the title in its popup" do
    offer = Offer.last
    image = offer.build_image(user: create(:user), title: "Lesecafé")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)

    visit offers_path

    find("#{map} .leaflet-marker-icon").click

    expect(page).to have_css("#{map} .leaflet-popup.map-popup-card.-with-image img.map-popup-card--image[alt='']",
                             visible: :all)
    expect(page).to have_css("#{map} .leaflet-popup a", text: "Lesecafé")
  end
end
