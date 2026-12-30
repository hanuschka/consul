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
    expect(page.evaluate_script("document.activeElement.classList.contains('list-toolbar--meta')")).to be true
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

  # The chosen filters stand in the line of the search. What does not fit there is not cut
  # off: a chip says how many more are chosen and leads to the filter box.
  context "with more chosen filters than the bar has room for" do
    let(:names) do
      ["Beleuchtung und Laternen", "Ampeln und Verkehrszeichen", "Denkmäler und Brunnen",
       "Spielplätze und Grünanlagen", "Gehwege und Radwege"]
    end

    before do
      create(:offer, title: "Stadtrundgang",
                     categories: names.map { |name| create(:offer_category, :offer_type, name: name) })
      page.driver.browser.manage.window.resize_to(1280, 900)
      visit offers_path

      names.each.with_index(1) do |name, chosen|
        within("#offers-sidebar") { find("label", text: name).click }
        expect(page).to have_css(".js-list-filter-chip", count: chosen, visible: :all)
      end
    end

    # Chips that reach over the right edge of their line.
    def cut_chips
      page.evaluate_script(<<~JS)
        (function(list) {
          var edge = list.getBoundingClientRect().right;

          return Array.prototype.filter.call(list.querySelectorAll("button"), function(chip) {
            return chip.offsetParent !== null && chip.getBoundingClientRect().right > edge + 1;
          }).length;
        })(document.querySelector(".js-list-filter-chips"))
      JS
    end

    def more_text(count)
      I18n.t("custom.list_toolbar.more_filters.other", count: count)
    end

    # Regression: the last chip was cut off in the middle of its name, the rest was only
    # reached by scrolling sideways, which nothing showed.
    it "shows whole chips only and says how many more are chosen" do
      expect(cut_chips).to eq 0

      shown = all(".js-list-filter-chip").size

      expect(shown).to be_between(1, 4)
      expect(page).to have_css(".js-list-filter-more", text: more_text(5 - shown), exact_text: true)
      expect(page.evaluate_script("document.querySelector('.list-toolbar').offsetHeight")).to be < 80
    end

    it "leads from the chip to the filter box" do
      find(".js-list-filter-more").click

      expect(page.evaluate_script("document.activeElement.closest('.filter-box') !== null")).to be true
    end

    it "counts down with the chosen filters and leaves once all of them fit" do
      first(".js-list-filter-chip").click

      expect(page).to have_css(".js-list-filter-chip", count: 4, visible: :all)
      expect(cut_chips).to eq 0

      hidden = 4 - all(".js-list-filter-chip").size
      text = hidden == 1 ? I18n.t("custom.list_toolbar.more_filters.one") : more_text(hidden)

      expect(hidden).to be >= 1
      expect(page).to have_css(".js-list-filter-more", text: text, exact_text: true)

      names[1..3].each.with_index(1) do |name, taken|
        within("#offers-sidebar") { find("label", text: name).click }
        expect(page).to have_css(".js-list-filter-chip", count: 4 - taken, visible: :all)
      end

      expect(page).to have_css(".js-list-filter-chip", count: 1)
      expect(page).to have_no_css(".js-list-filter-more")
    end

    it "keeps all chips on a phone, where they wrap" do
      page.driver.browser.manage.window.resize_to(390, 800)

      expect(page).to have_css(".js-list-filter-chip", count: 5)
      expect(page).to have_no_css(".js-list-filter-more")
    end
  end
end
