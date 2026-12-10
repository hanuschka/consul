require "rails_helper"

describe "Homepage header actions", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    set_setting("extended_option.general.title", "Welcome to")
    set_setting("welcomepage.projekt_search", "active")
    set_setting("extended_option.general.homepage_button_text", "Join in")
    set_setting("extended_option.general.homepage_button_link", "/projekts")
  end

  it "renders search and button on the header image and again in the phone menu" do
    get root_path

    page = Capybara.string(response.body)

    expect(page).to have_css(".homepage-image-header--group.-with-actions .homepage-search-form #search_text")
    expect(page).to have_css(".homepage-image-header--buttons a.homepage-image-header--button", text: "Join in")
    expect(page).to have_css("#responsive-menu .header--responsive-menu--search #responsive_menu_search_text")
    expect(page).to have_css("#responsive-menu .main-menu--cta a.header--responsive-menu--cta-button",
                             text: "Join in")
  end

  it "leaves the phone menu of other pages without search and buttons" do
    get projekts_path

    page = Capybara.string(response.body)

    expect(page).not_to have_css("#responsive-menu .header--responsive-menu--search")
    expect(page).not_to have_css("#responsive-menu .main-menu--cta")
  end

  it "renders neither group actions nor menu copies without search and button" do
    set_setting("welcomepage.projekt_search", nil)
    set_setting("extended_option.general.homepage_button_text", nil)

    get root_path

    page = Capybara.string(response.body)

    expect(page).to have_css(".homepage-image-header--group .homepage-image-header--title")
    expect(page).not_to have_css(".homepage-image-header--group.-with-actions")
    expect(page).not_to have_css(".homepage-image-header--buttons")
    expect(page).not_to have_css("#responsive-menu .main-menu--cta")
  end
end
