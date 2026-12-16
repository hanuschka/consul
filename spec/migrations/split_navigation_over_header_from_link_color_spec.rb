require "rails_helper"
require Rails.root.join("db/migrate/20261214200000_split_navigation_over_header_from_link_color")

describe SplitNavigationOverHeaderFromLinkColor do
  def migrate
    ActiveRecord::Migration.suppress_messages { SplitNavigationOverHeaderFromLinkColor.new.up }
  end

  def landing_page(slug, style, color)
    page = SiteCustomization::Page.create!(title: slug, slug: slug, status: "published", landing: true)
    page.update_columns(landing_navigation_over_header: style, landing_navigation_link_color: color)
    page
  end

  def homepage(style, color)
    Setting.find_by!(key: "extended_option.general.homepage_navigation_over_header")
           .update_column(:value, style)
    Setting.find_by!(key: "extended_option.general.homepage_navigation_link_color")
           .update_column(:value, color)
  end

  def landing_values(page)
    page.reload.attributes.values_at("landing_navigation_over_header", "landing_navigation_link_color")
  end

  def homepage_setting(name)
    Setting.find_by!(key: "extended_option.general.homepage_navigation_#{name}").value
  end

  it "keeps light text on the homepage as a white link colour without the veil" do
    homepage("clear_light", "#000000")

    migrate

    expect(homepage_setting("over_header")).to eq "clear"
    expect(homepage_setting("link_color")).to eq "#ffffff"
  end

  it "resets the old homepage link colour, which had no effect, to the dark ink" do
    homepage("veil", "#ffffff")

    migrate

    expect(homepage_setting("over_header")).to eq "veil"
    expect(homepage_setting("link_color")).to eq "#1b1f24"
  end

  it "brings the homepage link colour back where the deploy of CON-3633 removed it" do
    Setting.where(key: "extended_option.general.homepage_navigation_link_color").delete_all
    homepage_style = Setting.find_by!(key: "extended_option.general.homepage_navigation_over_header")
    homepage_style.update_column(:value, "clear_dark")

    migrate

    expect(homepage_setting("over_header")).to eq "clear"
    expect(homepage_setting("link_color")).to eq "#1b1f24"
  end

  it "maps each landing page to the veil on or off and its text to the link colour" do
    veiled = landing_page("mobil", "veil", "#ffffff")
    dark = landing_page("jung", "clear_dark", "#ff0000")
    light = landing_page("nacht", "clear_light", "#000000")

    migrate

    expect(landing_values(veiled)).to eq %w[veil #1b1f24]
    expect(landing_values(dark)).to eq %w[clear #1b1f24]
    expect(landing_values(light)).to eq %w[clear #ffffff]
  end
end
