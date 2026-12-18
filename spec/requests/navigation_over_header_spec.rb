require "rails_helper"

describe "Navigation over the header image", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def create_landing_page(slug, **attributes)
    SiteCustomization::Page.create!(title: "Mobilität", slug: slug, status: "published", landing: true,
                                    **attributes)
  end

  def bar_classes(path)
    get path

    Capybara.string(response.body).find(".top-bar-wrapper")[:class].split
  end

  def link_color(path)
    get path

    response.body[/--dt-nav-link-color: ([^;]+);/, 1]
  end

  it "keeps the white veil and the dark ink on the homepage and on landing pages by default" do
    landing_page = create_landing_page("mobil")

    expect(Setting["extended_option.general.homepage_navigation_over_header"]).to eq "veil"
    expect(landing_page.landing_navigation_over_header).to eq "veil"
    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"
    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-veil"
    expect(link_color(root_path)).to eq "#1b1f24"
    expect(link_color(page_path("mobil"))).to eq "#1b1f24"
  end

  it "follows the homepage setting on the homepage, not on a landing page" do
    create_landing_page("mobil")
    set_setting("extended_option.general.homepage_navigation_over_header", "clear")

    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-clear"
    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-veil"
  end

  it "follows the choice of a landing page on that page only" do
    create_landing_page("mobil", landing_navigation_over_header: "clear")

    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-clear"
    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"
  end

  it "lays the dark veil on the homepage or on a landing page that chose it" do
    create_landing_page("mobil", landing_navigation_over_header: "veil_dark")

    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-veil-dark"
    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"

    set_setting("extended_option.general.homepage_navigation_over_header", "veil_dark")

    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil-dark"
  end

  it "colours the navigation with the link colour of the homepage or the landing page, veil or not" do
    create_landing_page("mobil", landing_navigation_link_color: "#ffffff")
    set_setting("extended_option.general.homepage_navigation_link_color", "#c00000")

    expect(link_color(root_path)).to eq "#c00000"
    expect(link_color(page_path("mobil"))).to eq "#ffffff"

    set_setting("extended_option.general.homepage_navigation_over_header", "clear")

    expect(link_color(root_path)).to eq "#c00000"
  end

  it "writes nothing but a hex colour into the page" do
    set_setting("extended_option.general.homepage_navigation_link_color", "red; } body { display: none")

    expect(link_color(root_path)).to eq "#1b1f24"
  end

  it "swaps in the logo for transparent backgrounds only once one was uploaded" do
    expect(bar_classes(root_path)).not_to include "top-bar-wrapper--transparent-logo"

    logo = SiteCustomization::Image.find_or_create_by!(name: "logo_header_for_transparent")
    logo.image.attach(io: file_fixture("logo_header.png").open, filename: "logo_header.png",
                      content_type: "image/png")

    expect(bar_classes(root_path)).to include "top-bar-wrapper--transparent-logo"
  end

  it "falls back to the white veil when the homepage setting holds an unknown value" do
    set_setting("extended_option.general.homepage_navigation_over_header", "clear_light")

    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"
  end

  it "does not store an unknown value on a landing page" do
    landing_page = create_landing_page("mobil")

    expect(landing_page.update(landing_navigation_over_header: "clear_dark")).to be false
    expect(landing_page.reload.landing_navigation_over_header).to eq "veil"
  end
end
