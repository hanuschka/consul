require "rails_helper"

# On a phone the bar of a list keeps the search and the button "Filter"; the sorting and the
# switches stand in a line of their own below it, the number of entries is not shown. Content
# has to reflow at a width of 320 px.
describe "Toolbar of a list on a narrow phone", type: :system do
  before do
    Setting["process.municipal_plans"] = "active"
    create(:municipal_plan, :published, title: "Bridge in the park")
  end

  after { page.driver.browser.manage.window.resize_to(1200, 800) }

  def sideways_overflow
    page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  end

  def box(selector)
    page.evaluate_script("(function(r) { return [r.top, r.bottom, r.left, r.right]; })" \
                         "(document.querySelector('#{selector}').getBoundingClientRect())")
  end

  it "does not scroll sideways with a long name of the chosen sorting" do
    page.driver.browser.manage.window.resize_to(320, 700)

    visit municipal_plans_path

    expect(page).to have_css(".list-toolbar .dropdown-select-menu-toggle")
    page.execute_script(<<~JS)
      document.querySelector(".list-toolbar .dropdown-select-menu-toggle").textContent =
        "Redaktionelle Reihenfolge der Vorhaben";
    JS

    expect(sideways_overflow).to be <= 0
  end

  # An overview page with a map carries the sorting, the switch of the map and the switch of
  # the view in one line: the name of the sorting gives way, the switches stay whole.
  it "keeps sorting, map and view in one line of the page without one lying on the other" do
    Setting["process.proposals"] = "active"
    page.driver.browser.manage.window.resize_to(320, 700)

    visit proposals_path

    expect(page).to have_css(".list-toolbar--controls .js-list-map-switch")
    expect(page).to have_css(".list-toolbar--controls .js-resource-list-switch-view-button")
    page.execute_script(<<~JS)
      document.querySelector(".list-toolbar .dropdown-select-menu-toggle").textContent =
        "Meiste Unterstuetzung zuerst";
    JS

    sorting = box(".list-toolbar--controls > .resources-list--filter")
    toggle = box(".list-toolbar .dropdown-select-menu-toggle")
    map = box(".list-toolbar--controls .js-list-map-switch")
    view = box(".list-toolbar--controls .js-resource-list-switch-view-button")
    line = box(".list-toolbar--controls")

    expect(sideways_overflow).to be <= 0
    expect(toggle[3]).to be <= sorting[3] + 1
    expect(sorting[3]).to be <= map[2] + 1
    expect(map[3]).to be <= view[2] + 1
    expect(view[3]).to be <= line[3] + 1
  end

  # The number of entries is not shown on a phone (Tobias, 05.12.2026): the sorting follows the
  # search directly. A screen reader still reads the number.
  it "shows no number of entries and puts the sorting right below the search" do
    page.driver.browser.manage.window.resize_to(390, 800)

    visit municipal_plans_path

    expect(page).to have_css(".js-list-filter-button:not([hidden])")

    search = box(".list-toolbar--main")
    sorting = box(".list-toolbar--controls")
    count = box(".list-toolbar--count")

    expect(count[1] - count[0]).to be <= 1
    expect(count[3] - count[2]).to be <= 1
    expect(page).to have_css(".list-toolbar--count", text: /1/, visible: :all)
    expect(sorting[0] - search[1]).to be_between(0, 10)
  end

  # A list without a sorting and without a map has the switch of the view alone in its line:
  # it stands on the right, where it stands with a sorting beside it.
  it "keeps the switch of the view on the right where it stands alone" do
    Setting["process.polls"] = "active"
    create(:poll, name: "Name of the playground")
    page.driver.browser.manage.window.resize_to(390, 800)

    visit polls_path

    expect(page).not_to have_css(".list-toolbar--controls .resources-list--filter")

    view = box(".list-toolbar--controls .js-resource-list-switch-view-button")
    line = box(".list-toolbar--controls")

    expect(line[3] - view[3]).to be_between(0, 8)
  end

  # An introduction the editors wrote is shown on a phone too and folds after six lines, the
  # standard text stays away there (Resources::List::PageHeadComponent).
  describe "the introduction of an overview page" do
    before { page.driver.browser.manage.window.resize_to(390, 800) }

    it "stays away while it is the standard text" do
      visit municipal_plans_path

      expect(page).to have_css("main h1")
      expect(page).not_to have_css(".resource-page--intro-text", visible: :visible)
    end

    it "shows a text of the editors, folded with a button that opens it" do
      SiteCustomization::ContentBlock.custom_block_for("municipal_plans_index_welcome")
                                     .update!(body: "<p>#{"The city plans this for the coming years. " * 14}</p>")

      visit municipal_plans_path

      expect(page).to have_css(".resource-page--intro-text .collapse-text-widget--inner-content.-phone")
      expect(page).to have_button(I18n.t("custom.shared_components.collapse_text.show_more"))

      folded = box(".collapse-text-widget--inner-content")
      click_button I18n.t("custom.shared_components.collapse_text.show_more")

      expect(page).to have_css(".collapse-text-widget--expand-button[aria-expanded='true']",
                               text: I18n.t("custom.shared_components.collapse_text.show_less"))
      expect(box(".collapse-text-widget--inner-content")[1]).to be > folded[1]
    end

    it "shows a short text of the editors whole, without the button" do
      SiteCustomization::ContentBlock.custom_block_for("municipal_plans_index_welcome")
                                     .update!(body: "<p>The city plans this.</p>")

      visit municipal_plans_path

      expect(page).to have_css(".resource-page--intro-text", text: "The city plans this.")
      expect(page).not_to have_css(".collapse-text-widget--expand-button", visible: :visible)
    end

    it "folds nothing on a wide screen" do
      SiteCustomization::ContentBlock.custom_block_for("municipal_plans_index_welcome")
                                     .update!(body: "<p>#{"The city plans this for the coming years. " * 40}</p>")
      page.driver.browser.manage.window.resize_to(1200, 800)

      visit municipal_plans_path

      expect(page).to have_css(".resource-page--intro-text", text: "The city plans this")
      expect(page).not_to have_css(".collapse-text-widget--expand-button", visible: :visible)
    end
  end
end
