require "rails_helper"

describe NavbarItemsHelper do
  describe "#navbar_item_icon" do
    def icon_path_of(item)
      Nokogiri::HTML.fragment(helper.navbar_item_icon(item)).at_css("path, rect").to_html
    end

    def expected(name)
      Nokogiri::HTML.fragment(NavbarItemsHelper::NAVBAR_ICON_PATHS.fetch(name)).at_css("path, rect").to_html
    end

    it "is decorative" do
      html = helper.navbar_item_icon(NavbarItem.new(kind: :presets, preset: "projekts"))

      expect(html).to have_css "span.navbar-item-icon[aria-hidden='true'] svg"
    end

    it "derives the icon from the preset" do
      expect(icon_path_of(NavbarItem.new(kind: :presets, preset: "deficiency_reports"))).to eq expected(:warning)
      expect(icon_path_of(NavbarItem.new(kind: :presets, preset: "polls"))).to eq expected(:vote)
    end

    it "shows a folder for a projekt" do
      expect(icon_path_of(NavbarItem.new(kind: :projekts))).to eq expected(:folder)
    end

    it "shows the external icon for a link to another site" do
      item = NavbarItem.new(kind: :external, external_url: "https://www.example.org/rathaus")

      expect(icon_path_of(item)).to eq expected(:external)
    end

    it "shows the icon of the target for a link to this platform" do
      relative = NavbarItem.new(kind: :external, external_url: "/projekt_events")
      absolute = NavbarItem.new(kind: :external, external_url: "http://test.host/ideas/12")

      expect(icon_path_of(relative)).to eq expected(:calendar)
      expect(icon_path_of(absolute)).to eq expected(:lightbulb)
    end

    it "falls back to a page for other links to this platform" do
      item = NavbarItem.new(kind: :external, external_url: "/pages/beteiligung")

      expect(icon_path_of(item)).to eq expected(:page)
    end
  end

  describe "#navbar_entry_icon" do
    it "draws the tile for an entry of the mobile menu" do
      html = helper.navbar_entry_icon(:calendar, "mobile")

      expect(html).to have_css "span.navbar-item-icon[aria-hidden='true'] svg"
      expect(html).to include NavbarItemsHelper::NAVBAR_ICON_PATHS.fetch(:calendar)
    end

    it "leaves the bar of the desktop without icons" do
      expect(helper.navbar_entry_icon(:calendar, "desktop")).to be_nil
    end
  end

  describe "#navbar_item_url" do
    it "links the presets of the planned projects and the offer map" do
      municipal_plans = NavbarItem.new(kind: :presets, preset: "municipal_plans")
      offers = NavbarItem.new(kind: :presets, preset: "offers")

      expect(helper.navbar_item_url(municipal_plans)).to eq "/municipal_plans"
      expect(helper.navbar_item_url(offers)).to eq "/offers"
    end
  end
end
