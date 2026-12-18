require "rails_helper"

describe "Navigation over the header image", type: :system do
  def veil
    page.evaluate_script(
      "getComputedStyle(document.querySelector('.top-bar-wrapper'), '::before').display"
    )
  end

  def veil_background
    page.evaluate_script(
      "getComputedStyle(document.querySelector('.top-bar-wrapper'), '::before').backgroundImage"
    )
  end

  def ink
    page.evaluate_script(
      "getComputedStyle(document.querySelector('.top-bar')).getPropertyValue('--dt-ink').trim()"
    )
  end

  def card_ink
    page.evaluate_script(
      "getComputedStyle(document.querySelector('.top-bar .nav-flyout-block'))" \
      ".getPropertyValue('--dt-ink').trim()"
    )
  end

  def shown?(selector)
    page.evaluate_script("getComputedStyle(document.querySelector('#{selector}')).display") != "none"
  end

  def scroll_bar
    page.execute_script("document.querySelector('.js-sticky-header').classList.add('sticky-header')")
  end

  def upload_transparent_logo
    logo = SiteCustomization::Image.find_or_create_by!(name: "logo_header_for_transparent")
    logo.image.attach(io: file_fixture("logo_header.png").open, filename: "logo_header.png",
                      content_type: "image/png")
  end

  it "lays the white veil behind the dark navigation by default" do
    visit root_path

    expect(page).to have_css ".top-bar-wrapper--nav-veil"
    expect(veil).to eq "block"
    expect(ink).to eq "#1b1f24"
    expect(shown?(".top-logo--regular")).to be true
  end

  it "colours the navigation on the veil with the link colour of the homepage" do
    Setting["extended_option.general.homepage_navigation_link_color"] = "#c00000"

    visit root_path

    expect(veil).to eq "block"
    expect(ink).to eq "#c00000"
    expect(card_ink).to eq "#1b1f24"
  end

  it "shows the homepage header image without the veil and keeps the regular logo without an upload" do
    Setting["extended_option.general.homepage_navigation_over_header"] = "clear"

    visit root_path

    expect(page).to have_css ".top-bar-wrapper--nav-clear"
    expect(veil).to eq "none"
    expect(ink).to eq "#1b1f24"
    expect(shown?(".top-logo--regular")).to be true
  end

  it "turns the navigation of a landing page white with the logo for transparent backgrounds" do
    upload_transparent_logo
    SiteCustomization::Page.create!(title: "Mobilität", slug: "mobil", status: "published", landing: true,
                                    landing_navigation_over_header: "clear",
                                    landing_navigation_link_color: "#ffffff")

    visit "/mobil"

    expect(page).to have_css ".top-bar-wrapper--nav-clear"
    expect(veil).to eq "none"
    expect(ink).to eq "#ffffff"
    expect(shown?(".top-logo--for-trasparent")).to be true
    expect(shown?(".top-logo--regular")).to be false

    scroll_bar

    expect(ink).to eq "#1b1f24"
    expect(shown?(".top-logo--regular")).to be true
    expect(shown?(".top-logo--for-trasparent")).to be false
  end

  it "lays the dark veil behind white links with the logo for transparent backgrounds" do
    upload_transparent_logo
    Setting["extended_option.general.homepage_navigation_over_header"] = "veil_dark"
    Setting["extended_option.general.homepage_navigation_link_color"] = "#ffffff"

    visit root_path

    expect(page).to have_css ".top-bar-wrapper--nav-veil-dark"
    expect(veil).to eq "block"
    expect(veil_background).to include "rgba(0, 0, 0, 0.7)"
    expect(ink).to eq "#ffffff"
    expect(shown?(".top-logo--for-trasparent")).to be true
    expect(shown?(".top-logo--regular")).to be false

    scroll_bar

    expect(veil_background).to eq "none"
    expect(ink).to eq "#1b1f24"
    expect(shown?(".top-logo--regular")).to be true
  end

  it "keeps the white veil light" do
    visit root_path

    expect(veil_background).to include "rgba(255, 255, 255, 0.94)"
  end

  it "keeps the open phone menu dark on white whatever the link colour" do
    Setting["extended_option.general.homepage_navigation_link_color"] = "#ffffff"
    page.driver.browser.manage.window.resize_to(400, 800)

    visit root_path

    expect(ink).to eq "#ffffff"

    click_button I18n.t("custom.links.menu.mobile.menu_label")

    expect(ink).to eq "#1b1f24"
  ensure
    page.driver.browser.manage.window.resize_to(1200, 800)
  end
end
