require "rails_helper"

# A map to draw on is worked with the keyboard too: the arrow keys move it, Enter sets the
# marker in its middle (maps/leaflet.js). The larger view of every map is a sheet above the
# blurred page, never the whole window (custom/map_larger_view.js).
describe "Map with the keyboard and in the larger view", type: :system do
  let(:admin) { create(:administrator).user }
  let(:map) { ".offer-form .map_location" }

  def marker_coordinates
    features = JSON.parse(find("[data-features-input-for]", visible: false).value.presence || "{}")["features"]

    features.to_a.map { |feature| feature["geometry"]["coordinates"] }
  end

  def map_centre
    page.evaluate_script(<<~JS)
      (function() {
        var element = document.querySelector("#{map}");
        var instance = App.Map.maps.find(function(candidate) { return candidate.element === element; });
        var centre = instance.map.getCenter();
        return [centre.lng, centre.lat];
      })()
    JS
  end

  # The arrow keys move the map with a short movement; wait until it stands.
  def still_map_centre
    centre = nil

    page.document.synchronize do
      previous = centre
      sleep 0.2
      centre = map_centre
      raise Capybara::ExpectationNotMet, "the map still moves" unless previous == centre
    end

    centre
  end

  # The map grows out of its place; measure it once it stands in the sheet.
  def expect_larger_view_open
    expect(page).to have_css("#{map}.expanded")

    page.document.synchronize do
      moving = page.evaluate_script("document.querySelector('#{map}').getAnimations().length")
      raise Capybara::ExpectationNotMet, "the map still grows" unless moving.zero?
    end
  end

  def box(selector)
    page.evaluate_script("(function(r) { return [r.top, r.right, r.bottom, r.left]; })" \
                         "(document.querySelector('#{selector}').getBoundingClientRect())")
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    create(:offer_category, :offer_type, name: "Kurs")
    create(:offer_category, :social_area, name: "Nord")
    login_as(admin)
    visit new_offer_path
    expect(page).to have_css("#{map}.leaflet-container")
  end

  it "tells how the map is worked with the keyboard" do
    hint = find(map)["aria-describedby"]

    expect(page).to have_css("##{hint}.show-for-sr", visible: :all, text: I18n.t("custom.map.place_by_keyboard"))
    expect(find(map)["tabindex"]).to eq "0"
  end

  it "keeps the marker that follows the mouse out of the order of the Tab key" do
    expect(page).to have_css("#{map} .leaflet-marker-pane > [tabindex='-1'][aria-hidden='true']", visible: :all)
    expect(page).not_to have_css("#{map} .leaflet-marker-pane > [tabindex='0']", visible: :all)
  end

  it "sets the marker in the middle of the map with Enter and says so" do
    find(map).send_keys(:right, :right, :down)
    centre = still_map_centre

    find(map).send_keys(:enter)

    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "no marker yet" if marker_coordinates.empty?
    end
    expect(marker_coordinates.first[0]).to be_within(0.0001).of(centre[0])
    expect(marker_coordinates.first[1]).to be_within(0.0001).of(centre[1])
    expect(page).to have_css("[role='status'].show-for-sr", visible: :all,
                                                            text: I18n.t("custom.map.marker_placed"))
  end

  describe "the larger view" do
    after { page.driver.browser.manage.window.resize_to(1200, 800) }

    it "lies as a sheet above the blurred page, keeps the place of the map and closes on a click beside it" do
      page.driver.browser.manage.window.resize_to(1400, 900)
      place = box(map)

      find("#{map} .js-map-expand-toggle").click

      expect_larger_view_open
      expect(page).to have_css(".map-larger-backdrop", visible: :all)
      expect(page).to have_css(".map-larger-spot", visible: :all)
      top, right, bottom, left = page.evaluate_script(
        "(function(r) { return [r.top, r.right, r.bottom, r.left]; })" \
        "(document.querySelector('#{map}').getBoundingClientRect())"
      )
      viewport = page.evaluate_script("[window.innerWidth, window.innerHeight]")
      expect(top).to be > 0
      expect(left).to be > 0
      expect(right).to be < viewport[0]
      expect(bottom).to be < viewport[1]
      expect(box(".map-larger-spot")[2] - box(".map-larger-spot")[0]).to be_within(1).of(place[2] - place[0])

      page.execute_script("document.querySelector('.map-larger-backdrop').click()")

      expect(page).not_to have_css("#{map}.expanded")
      expect(page).not_to have_css(".map-larger-backdrop, .map-larger-spot, .map-larger-shadow", visible: :all)
    end

    it "takes the whole screen on a phone" do
      page.driver.browser.manage.window.resize_to(390, 800)

      find("#{map} .js-map-expand-toggle").click

      expect_larger_view_open
      top, right, _bottom, left = box(map)
      expect([top, left]).to eq [0, 0]
      expect(right).to eq page.evaluate_script("window.innerWidth")
    end
  end
end
