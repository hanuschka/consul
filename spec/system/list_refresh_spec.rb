require "rails_helper"

describe "A list page shows another selection without a page load", type: :system do
  let(:title_desc) { I18n.t("custom.offers.index.orders.title_desc") }

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    Setting["process.offers"] = "active"
    create(:offer, title: "Lesecafe")
    create(:offer, title: "Sprechstunde")
  end

  # A mark on the window is gone after a page load.
  def mark_page
    expect(page).to have_css(".js-resources-list")
    page.execute_script("window.__samePage = true")
  end

  def same_page?
    page.evaluate_script("window.__samePage === true")
  end

  it "exchanges the list for a search and says so to screen readers" do
    visit offers_path
    mark_page

    find("#search_text").send_keys("Lesecafe", :enter)

    expect(page).to have_current_path(/search=Lesecafe/)
    expect(page).to have_css(".resources-list--inner > li", count: 1)
    expect(page).to have_css(".resources-list--inner > li", text: "Lesecafe")
    expect(page).to have_no_css(".js-resources-list[aria-busy]")
    hits = I18n.t("custom.list_toolbar.count.offers", count: 1)
    expect(page).to have_css("#list-refresh-status[role='status']",
                             text: I18n.t("custom.list_refresh.updated_with_count", count: hits), visible: :all)
    expect(same_page?).to be true
    expect(page.evaluate_script("document.activeElement.id")).to eq "search_text"
    expect(find("#search_text").value).to eq "Lesecafe"
  end

  it "keeps the page where it is while the sorting changes" do
    visit offers_path
    mark_page

    # The toggle stays in view below the sticky header, so the browser has no reason to scroll for the click.
    page.execute_script("document.body.style.paddingBottom = '3000px'")
    page.execute_script("window.scrollTo(0, document.querySelector('.js-dropdown-select-menu-toggle')" \
                        ".getBoundingClientRect().top + window.scrollY - 150)")

    find(".js-list-head .js-dropdown-select-menu-toggle").click
    expect(page).to have_css(".js-list-head .js-dropdown-select-menu-item a", text: title_desc)
    before = page.evaluate_script("window.scrollY")
    expect(before).to be > 0

    find(".js-list-head .js-dropdown-select-menu-item a", text: title_desc).click

    expect(page).to have_current_path(/order=title_desc/)
    expect(page).to have_css(".resources-list--inner > li:first-child", text: "Sprechstunde")
    expect(page).to have_css(".js-list-head .js-dropdown-select-menu-toggle", text: title_desc)
    expect(same_page?).to be true
    expect(page.evaluate_script("window.scrollY")).to be_within(2).of(before)
  end

  it "follows the Back button without a page load" do
    visit offers_path
    mark_page

    find("#search_text").send_keys("Lesecafe", :enter)
    expect(page).to have_css(".resources-list--inner > li", count: 1)

    page.go_back

    expect(page).to have_css(".resources-list--inner > li", count: 2)
    expect(page).to have_current_path(offers_path)
    expect(same_page?).to be true
  end
end
