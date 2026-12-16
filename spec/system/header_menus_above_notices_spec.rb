require "rails_helper"

describe "Header menus above notices", type: :system do
  let(:user) { create(:user, email: "menu@consul.dev") }
  let!(:initial_window_size) { Capybara.current_window.size }
  let(:notice) { ".toast-stack .toast" }

  after { Capybara.current_window.resize_to(*initial_window_size) }

  def sign_in_through_form
    visit new_user_session_path

    within(".sign-in--form") do
      fill_in "user_login", with: user.email
      fill_in "user_password", with: user.password
      click_button "Sign in"
    end

    expect(page).to have_css notice, text: "You have been signed in successfully."
  end

  # Texts of the visible links in the given menu that something else lies on
  def covered_links(selector)
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("#{selector} a")).filter(function(link) {
        return link.offsetParent;
      }).filter(function(link) {
        var box = link.getBoundingClientRect();
        var hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2);
        return !hit || !(hit === link || link.contains(hit));
      }).map(function(link) {
        return link.textContent.trim();
      })
    JS
  end

  def visible_link_count(selector)
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("#{selector} a")).filter(function(link) {
        return link.offsetParent;
      }).length
    JS
  end

  def uncovered?(selector)
    page.evaluate_script(<<~JS)
      (function() {
        var element = document.querySelector("#{selector}");
        var box = element.getBoundingClientRect();
        var hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2);
        return !!hit && (hit === element || element.contains(hit));
      })()
    JS
  end

  before { Capybara.current_window.resize_to(1280, 800) }

  it "shows the open account menu above the notice after signing in" do
    sign_in_through_form
    account_menu = ".header--navigation .main-navigation-item-account--wrapper > ul.nav-flyout-block"

    find(".header--navigation .main-navigation-item-account--wrapper").hover

    expect(page).to have_css account_menu, visible: :visible
    expect(visible_link_count(account_menu)).to be > 1
    expect(covered_links(account_menu)).to eq []
  end

  it "shows the open language menu above the notice" do
    Setting["extended_feature.general.language_switcher_in_menu"] = true
    sign_in_through_form
    language_menu = ".header--navigation .locale-menu > ul.nav-flyout-block"

    find(".header--navigation .locale-menu--toggle").hover

    expect(page).to have_css language_menu, visible: :visible
    expect(visible_link_count(language_menu)).to be > 1
    expect(covered_links(language_menu)).to eq []
  end

  it "shows the open phone menu above the notice" do
    sign_in_through_form
    Capybara.current_window.resize_to(390, 844)

    expect(page).to have_css notice, visible: :visible

    find(".js-toggle-mobile-menu").click

    expect(page).to have_css "#responsive-menu", visible: :visible
    expect(visible_link_count("#responsive-menu")).to be > 1
    expect(covered_links("#responsive-menu .header--responsive-menu--user")).to eq []
  end

  it "shows the notice again once the menu is closed" do
    sign_in_through_form

    find(".header--navigation .main-navigation-item-account--wrapper").hover
    find("main").hover

    expect(page).to have_css notice, visible: :visible
    expect(uncovered?("#{notice} .toast__close")).to be true

    find("#{notice} .toast__close").click

    expect(page).not_to have_css notice
  end
end
