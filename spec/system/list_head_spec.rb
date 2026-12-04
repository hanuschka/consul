require "rails_helper"

# The head of a list (decided 04.12.2026): one bar with search, sorting, the switch of the map
# and the switch of the view; below it the number of entries and the chosen filters. The bar
# stays below the menu while the list scrolls. On a phone the filter box opens as a sheet.
describe "Head of a list", type: :system do
  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  let(:sport) { create(:offer_category, :offer_type, name: "Sportkurs") }

  before do
    Setting["process.offers"] = "active"
    offer = create(:offer, title: "Lesecafé")
    offer.create_map_location!(
      latitude: 50.9, longitude: 11.6, zoom: 12, skip_masterportal_geocoding: true,
      features: { type: "FeatureCollection",
                  features: [{ type: "Feature", geometry: { type: "Point", coordinates: [11.6, 50.9] },
                               properties: {} }] }
    )
    create(:offer, title: "Schwimmkurs", categories: [sport])
  end

  after { page.driver.browser.manage.window.resize_to(1200, 800) }

  def count_text(count)
    I18n.t("custom.list_toolbar.count.offers", count: count)
  end

  it "hides and shows the map and keeps the choice for the next visit" do
    visit offers_path

    expect(page).to have_css(".js-offers-map-container.leaflet-container")
    switch = find(".js-list-map-switch[aria-pressed='true']")

    switch.click

    expect(page).to have_css(".js-list-map-switch[aria-pressed='false']")
    expect(page).to have_css("#offers-map-panel[hidden]", visible: :all)

    visit offers_path

    expect(page).to have_css("#offers-map-panel[hidden]", visible: :all)
    find(".js-list-map-switch").click

    expect(page).to have_css(".js-list-map-switch[aria-pressed='true']")
    expect(page).to have_css(".js-offers-map-container.leaflet-container .leaflet-marker-icon")
  end

  it "shows a chosen filter below the bar, the chip takes it back" do
    visit offers_path

    expect(page).to have_css(".list-toolbar--count", text: count_text(2))

    within("#offers-sidebar") { find("label", text: "Sportkurs").click }

    expect(page).to have_css(".list-toolbar--count", text: count_text(1))
    chip = find(".js-list-filter-chip", text: "Sportkurs")
    expect(chip["aria-label"]).to eq I18n.t("custom.list_toolbar.remove_filter", name: "Sportkurs")

    chip.click

    expect(page).to have_css(".list-toolbar--count", text: count_text(2))
    expect(page).to have_no_css(".js-list-filter-chip")
    expect(page.evaluate_script("document.activeElement.classList.contains('list-toolbar--under')")).to be true
  end

  it "keeps the bar below the menu while the list scrolls" do
    visit offers_path

    expect(page).to have_css(".list-toolbar")
    page.execute_script("document.body.style.paddingBottom = '3000px'")
    page.execute_script("window.scrollTo(0, document.querySelector('.list-toolbar').getBoundingClientRect().top + " \
                        "window.scrollY + 600)")

    menu = page.evaluate_script("document.querySelector('.js-sticky-header').getBoundingClientRect().bottom")
    bar = page.evaluate_script("document.querySelector('.list-toolbar').getBoundingClientRect().top")

    expect(bar).to be_within(1).of(menu + 8)
  end

  it "opens the filters as a sheet on a phone and returns to the button" do
    page.driver.browser.manage.window.resize_to(390, 800)
    visit offers_path

    button = find(".js-list-filter-button")
    expect(page).to have_no_css("#offers-sidebar .filter-box")

    button.click

    expect(page).to have_css(".filter-box.-open[role='dialog'][aria-modal='true']")
    within(".filter-box.-open") { find("label", text: "Sportkurs").click }

    expect(page).to have_css(".list-toolbar--count", text: count_text(1))
    expect(page).to have_css(".filter-box.-open")
    expect(page).to have_css(".js-list-filter-badge", text: "1")

    find(".list-filter-sheet--done").click

    expect(page).to have_no_css(".filter-box.-open")
    expect(page.evaluate_script("document.activeElement.classList.contains('js-list-filter-button')")).to be true
    expect(page).to have_css(".js-list-filter-chip", text: "Sportkurs")
  end
end
