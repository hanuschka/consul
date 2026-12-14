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

  it "keeps the white veil on the homepage and on landing pages by default" do
    landing_page = create_landing_page("mobil")

    expect(Setting["extended_option.general.homepage_navigation_over_header"]).to eq "veil"
    expect(landing_page.landing_navigation_over_header).to eq "veil"
    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"
    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-veil"
  end

  it "follows the homepage setting on the homepage, not on a landing page" do
    create_landing_page("mobil")
    set_setting("extended_option.general.homepage_navigation_over_header", "clear_dark")

    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-clear-dark"
    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-veil"
  end

  it "follows the choice of a landing page on that page only" do
    create_landing_page("mobil", landing_navigation_over_header: "clear_light")

    expect(bar_classes(page_path("mobil"))).to include "top-bar-wrapper--nav-clear-light"
    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"
  end

  it "falls back to the white veil when the homepage setting holds an unknown value" do
    set_setting("extended_option.general.homepage_navigation_over_header", "purple")

    expect(bar_classes(root_path)).to include "top-bar-wrapper--nav-veil"
  end

  it "does not store an unknown value on a landing page" do
    landing_page = create_landing_page("mobil")

    expect(landing_page.update(landing_navigation_over_header: "purple")).to be false
    expect(landing_page.reload.landing_navigation_over_header).to eq "veil"
  end
end
