require "rails_helper"

describe "Rating a point-of-interest pin in its popup", type: :system do
  let(:popup) { ".leaflet-popup.map-popup-card" }
  let(:row) { "#{popup} .map-popup-card--vote" }
  let(:layer) { "#{popup} .map-popup-card--layer" }
  let(:marker) { ".resources-list--map .leaflet-marker-icon" }
  let(:projekt) { create(:projekt, activated: true) }
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: projekt, active: true,
                                                start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let(:category) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
  end
  let(:user) { create(:user) }
  let(:up_label) { I18n.t("custom.projekt_phases.point_of_interest_phases.pins.rating.up") }
  let(:down_label) { I18n.t("custom.projekt_phases.point_of_interest_phases.pins.rating.down") }

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before { set_phase_setting("feature.general.pin_ratings", "active") }

  def set_phase_setting(key, value)
    phase.settings.find_by!(key: key).update!(value: value)
  end

  # The map of the phase starts at the centre of the default map, so the pin goes there.
  def create_pin
    default_map = MapLocation.default
    latitude = (default_map.latitude || Setting["map.latitude"]).to_f
    longitude = (default_map.longitude || Setting["map.longitude"]).to_f
    geometry = { "type" => "Point", "coordinates" => [longitude, latitude] }
    point = { "type" => "FeatureCollection",
              "features" => [{ "type" => "Feature", "properties" => {}, "geometry" => geometry }] }

    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), projekt_point_of_interest_category: category, title: "Rats-Apotheke",
      map_location_attributes: { latitude: latitude, longitude: longitude, zoom: 15, features: point }
    )
  end

  def open_popup
    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)

    find("#{marker} .map-icon").click
  end

  def rating_button(label)
    find("#{row} button[aria-label^='#{label}']")
  end

  it "rates, changes and withdraws, with counts and badges updating without a reload" do
    create_pin
    login_as(user)
    open_popup

    within(row) do
      expect(page).to have_button(count: 2)
      expect(rating_button(up_label)["aria-pressed"]).to eq "false"
      expect(rating_button(up_label)["aria-label"]).to eq "#{up_label}: 0"
    end
    expect(page).not_to have_css("#{marker} .map-marker--rating-badge")

    rating_button(up_label).click

    expect(page).to have_css("#{row} button[aria-label='#{up_label}: 1'][aria-pressed='true']")
    expect(page).to have_css("#{marker} .map-marker--rating-badge.-up", text: "1")
    expect(page).to have_css("#{marker} .map-marker--rating-badge.-up i.fa-thumbs-up")
    expect(page).not_to have_css("#{marker} .map-marker--rating-badge.-down")

    rating_button(down_label).click

    expect(page).to have_css("#{row} button[aria-label='#{up_label}: 0'][aria-pressed='false']")
    expect(page).to have_css("#{row} button[aria-label='#{down_label}: 1'][aria-pressed='true']")
    expect(page).to have_css("#{marker} .map-marker--rating-badge.-down", text: "1")
    expect(page).to have_css("#{marker} .map-marker--rating-badge.-down i.fa-thumbs-down")
    expect(page).not_to have_css("#{marker} .map-marker--rating-badge.-up")

    rating_button(down_label).click

    expect(page).to have_css("#{row} button[aria-label='#{down_label}: 0'][aria-pressed='false']")
    expect(page).not_to have_css("#{marker} .map-marker--rating-badge")
    expect(Vote.where(voter: user).count).to eq 0
  end

  it "offers only thumbs up when thumbs down is switched off" do
    set_phase_setting("feature.general.pin_ratings_up_only", "active")
    create_pin
    login_as(user)
    open_popup

    within(row) do
      expect(page).to have_button(count: 1)
      expect(page).to have_css("button[aria-label='#{up_label}: 0']")
    end
  end

  it "shows the counts after the phase has ended and gives the reason over the card on a click" do
    create_pin.rate!(create(:user), "up")
    phase.update!(start_date: 2.weeks.ago, end_date: 1.day.ago)
    login_as(user)
    open_popup

    reason = I18n.t("custom.projekt_phases.permission_problem.votes_component.shared.phase_expired")

    expect(page).to have_css("#{row} button[aria-label='#{up_label}: 1']")
    expect(page).to have_css("#{row} button[aria-label='#{down_label}: 0']")
    expect(page).to have_css("#{marker} .map-marker--rating-badge.-up", text: "1")
    expect(page).not_to have_css(layer)

    rating_button(up_label).click

    expect(page).to have_css("#{layer} .map-popup-card--layer-text", text: reason)
    expect(page).not_to have_css("#{layer} .map-popup-card--layer-action")
    expect(Vote.where(voter: user).count).to eq 0
  end

  it "moves the keyboard focus to the reason when a rating is refused, and back to the thumb" do
    create_pin
    login_as(user)
    open_popup
    expect(page).to have_css("#{row} button", count: 2)
    phase.update!(start_date: 2.weeks.ago, end_date: 1.day.ago)

    rating_button(up_label).click

    expect(page).to have_css(layer)
    expect(page.evaluate_script("document.activeElement.className")).to eq "map-popup-card--layer"

    find("#{layer} .map-popup-card--layer-back").click

    expect(page).not_to have_css(layer)
    expect(page).to have_css(popup)
    expect(page.evaluate_script("document.activeElement.getAttribute('data-side')")).to eq "up"
  end

  it "asks visitors to sign in" do
    create_pin
    open_popup

    rating_button(up_label).click

    expect(page).to have_css("#{layer} a[href*='#{new_user_session_path}']")
    expect(Vote.count).to eq 0
  end

  it "shows no rating row and no badges when ratings are switched off" do
    create_pin.rate!(create(:user), "up")
    set_phase_setting("feature.general.pin_ratings", "")
    open_popup

    expect(page).to have_css(popup)
    expect(page).not_to have_css(row)
    expect(page).not_to have_css("#{marker} .map-marker--rating-badge")
  end
end
