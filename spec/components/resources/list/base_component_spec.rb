require "rails_helper"

describe Resources::List::BaseComponent, type: :component do
  it "carries the text the page script says after an exchange of the list, with a place for the number" do
    render_inline(described_class.new)

    label = page.find(".js-resources-list")["data-refreshed-label"]

    expect(label).to eq I18n.t("custom.list_refresh.updated", shown: "{shown}")
    expect(label).to include "{shown}"
  end

  describe "the views" do
    def render_list(**options)
      render_inline(described_class.new(views: Resources::List::Views::ALL, **options)) do |c|
        c.with_table { "<table class='the-table'></table>".html_safe }
        c.with_items { "<li class='an-item'></li>".html_safe }
        c.with_own_view { "<div class='a-calendar'></div>".html_safe }
      end
    end

    it "renders the items in the tiles and names the views for the script" do
      render_list

      list = page.find(".js-resources-list")
      expect(list[:class]).to include "-view-tiles"
      expect(list["data-view-cookie"]).to eq "resources_view"
      expect(list["data-views"]).to eq "tiles rows table"
      expect(page).to have_css(".resources-list--inner .an-item")
      expect(page).not_to have_css(".the-table")
    end

    it "renders the items as rows with the class of the wide list" do
      vc_test_request.cookies["resources_view"] = "rows"

      render_list

      expect(page.find(".js-resources-list")[:class]).to include("-view-rows", "-wide")
      expect(page).to have_css(".an-item")
    end

    it "renders only the table in the table view" do
      vc_test_request.cookies["resources_view"] = "table"

      render_list

      expect(page).to have_css(".resources-list--body .the-table")
      expect(page).not_to have_css(".resources-list--inner")
      expect(page).not_to have_css(".an-item")
    end

    it "renders the view of its own in place of the items while it is in use" do
      vc_test_request.cookies["events_view"] = "calendar"
      calendar = { key: "calendar", icon: "far fa-calendar-alt", label: "Kalender" }

      render_inline(described_class.new(views: ["tiles", calendar], view_cookie: "events_view")) do |c|
        c.with_items { "<li class='an-item'></li>".html_safe }
        c.with_own_view { "<div class='a-calendar'></div>".html_safe }
      end

      expect(page).to have_css(".resources-list--body .a-calendar")
      expect(page).not_to have_css(".an-item")
    end
  end
end
