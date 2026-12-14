require "rails_helper"

describe "Navigation over the header image", type: :system do
  def veil
    page.evaluate_script(
      "getComputedStyle(document.querySelector('.top-bar-wrapper'), '::before').display"
    )
  end

  def ink
    page.evaluate_script(
      "getComputedStyle(document.querySelector('.top-bar')).getPropertyValue('--dt-ink').trim()"
    )
  end

  def shown?(selector)
    page.evaluate_script("getComputedStyle(document.querySelector('#{selector}')).display") != "none"
  end

  def scroll_bar
    page.execute_script("document.querySelector('.js-sticky-header').classList.add('sticky-header')")
  end

  it "lays the white veil behind the dark navigation by default" do
    visit root_path

    expect(page).to have_css ".top-bar-wrapper--nav-veil"
    expect(veil).to eq "block"
    expect(shown?(".top-logo--regular")).to be true
  end

  it "shows the homepage header image without the veil and keeps the text dark" do
    Setting["extended_option.general.homepage_navigation_over_header"] = "clear_dark"

    visit root_path

    expect(page).to have_css ".top-bar-wrapper--nav-clear-dark"
    expect(veil).to eq "none"
    expect(ink).to eq "#1b1f24"
    expect(shown?(".top-logo--regular")).to be true
  end

  it "turns the navigation of a landing page white with the logo for transparent backgrounds" do
    SiteCustomization::Page.create!(title: "Mobilität", slug: "mobil", status: "published", landing: true,
                                    landing_navigation_over_header: "clear_light")

    visit "/mobil"

    expect(page).to have_css ".top-bar-wrapper--nav-clear-light"
    expect(veil).to eq "none"
    expect(ink).to eq "#fff"
    expect(shown?(".top-logo--for-trasparent")).to be true
    expect(shown?(".top-logo--regular")).to be false

    scroll_bar

    expect(ink).to eq "#1b1f24"
    expect(shown?(".top-logo--regular")).to be true
    expect(shown?(".top-logo--for-trasparent")).to be false
  end
end
