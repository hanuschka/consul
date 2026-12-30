require "rails_helper"

describe Resources::List::ToolbarComponent, type: :component do
  describe "the switch between the views" do
    let(:switch) { ".resources-list--switch-view-button.js-resource-list-switch-view[role='group']" }

    def view_modes
      page.all(".js-resource-list-view-option").map { |button| button["data-view-mode"] }
    end

    it "is a group of buttons with one button for tiles and rows" do
      render_inline(described_class.new)

      expect(page).to have_css("#{switch}[aria-label='#{I18n.t("custom.list_views.switch")}']", count: 1)
      expect(view_modes).to eq %w[tiles rows]
      expect(page).to have_css("#{switch} button[type='button'].resources-list--switch-view-option " \
                               "i[aria-hidden='true']", count: 2)
    end

    it "offers the table as a third view, which has the markup of its own" do
      render_inline(described_class.new(views: Resources::List::Views::ALL))

      expect(view_modes).to eq %w[tiles rows table]
      expect(page.find("[data-view-mode='tiles']")["data-view-markup"]).to eq "items"
      expect(page.find("[data-view-mode='rows']")["data-view-markup"]).to eq "items"
      expect(page.find("[data-view-mode='table']")["data-view-markup"]).to eq "table"
    end

    it "names each button after its view, for the eye and for a screen reader" do
      render_inline(described_class.new(views: Resources::List::Views::ALL))

      %w[tiles rows table].each do |key|
        label = I18n.t("custom.list_views.#{key}")
        expect(page).to have_css("button[data-view-mode='#{key}'][title='#{label}'] .show-for-sr",
                                 text: label)
      end
    end

    it "presses the button of the view in use, the tiles at first" do
      render_inline(described_class.new(views: Resources::List::Views::ALL))

      expect(page).to have_css("[data-view-mode='tiles'][aria-pressed='true']")
      expect(page).to have_css("[data-view-mode='rows'][aria-pressed='false']")
      expect(page).to have_css("[data-view-mode='table'][aria-pressed='false']")
    end

    it "presses the button of the default view" do
      render_inline(described_class.new(views: Resources::List::Views::ALL, default_view: "table"))

      expect(page).to have_css("[data-view-mode='table'][aria-pressed='true']")
      expect(page).to have_css("[data-view-mode='tiles'][aria-pressed='false']")
    end

    it "presses the button of the view in the cookie, the default being another one" do
      with_request_url("/") do
        vc_test_request.cookies["my_view"] = "rows"
        render_inline(described_class.new(views: Resources::List::Views::ALL, default_view: "table",
                                          view_cookie: "my_view"))
      end

      expect(page).to have_css("[data-view-mode='rows'][aria-pressed='true']")
      expect(page).to have_css("[data-view-mode='table'][aria-pressed='false']")
    end

    it "ignores the old cookie of the two views" do
      with_request_url("/") do
        vc_test_request.cookies["wide_resources"] = "true"
        render_inline(described_class.new)
      end

      expect(page).to have_css("[data-view-mode='tiles'][aria-pressed='true']")
    end

    it "falls back to the rows where the cookie names the table but the list has none" do
      with_request_url("/") do
        vc_test_request.cookies["resources_view"] = "table"
        render_inline(described_class.new)
      end

      expect(page).to have_css("[data-view-mode='rows'][aria-pressed='true']")
    end

    it "puts the view in use and its cookie on the head, for the script" do
      with_request_url("/") do
        vc_test_request.cookies["my_view"] = "table"
        render_inline(described_class.new(views: Resources::List::Views::ALL, view_cookie: "my_view"))
      end

      head = page.find(".list-head.js-list-head")
      expect(head[:class].split).to include("-view-table")
      expect(head[:class].split).not_to include("-wide")
      expect(head["data-view-cookie"]).to eq "my_view"
      expect(head["data-views"]).to eq "tiles rows table"
    end

    it "marks the head of the rows as wide" do
      with_request_url("/") do
        vc_test_request.cookies["resources_view"] = "rows"
        render_inline(described_class.new)
      end

      expect(page.find(".list-head")[:class].split).to include("-view-rows", "-wide")
    end

    it "stays away where the list has one view only" do
      render_inline(described_class.new(hide_view_mode_button: true, text_search_enabled: true,
                                        i18n_namespace: "custom.proposals.index"))

      expect(page).not_to have_css(".js-resource-list-switch-view")

      render_inline(described_class.new(views: %w[tiles], text_search_enabled: true,
                                        i18n_namespace: "custom.proposals.index"))

      expect(page).not_to have_css(".js-resource-list-switch-view")
    end
  end

  describe "the bar" do
    it "is one card with the search, the number of entries beside it and the controls" do
      render_inline(described_class.new(i18n_namespace: "custom.proposals.index", text_search_enabled: true,
                                        count: 6, kind: :contributions))

      expect(page).to have_css(".list-head.js-list-head > .list-toolbar .list-toolbar--search[role='search']")
      expect(page).to have_css(".list-head > .list-toolbar .list-toolbar--controls .js-resource-list-switch-view")
      expect(page).to have_css(".list-head > .list-toolbar > .list-toolbar--main + .list-toolbar--meta .list-toolbar--count",
                               text: I18n.t("custom.list_toolbar.count.contributions", count: 6))
    end

    it "names what the search searches, else it says only search" do
      render_inline(described_class.new(i18n_namespace: "custom.proposals.index", text_search_enabled: true,
                                        search_placeholder: :contributions))

      field = page.find(".list-toolbar--search input[name='search']")
      expect(field["placeholder"]).to eq I18n.t("custom.list_toolbar.search_placeholder.contributions")
      expect(field["aria-label"]).to eq I18n.t("custom.list_toolbar.search_placeholder.contributions")

      render_inline(described_class.new(i18n_namespace: "custom.proposals.index", text_search_enabled: true))

      field = page.find(".list-toolbar--search input[name='search']")
      expect(field["placeholder"]).to eq I18n.t("custom.list_toolbar.search_form.placeholder")
      expect(field["aria-label"]).to eq I18n.t("custom.list_toolbar.search_form.placeholder").sub(/(\.\.\.|…)\z/, "")
    end

    it "says how many entries of all the selection shows" do
      render_inline(described_class.new(count: 1, total: 6, kind: :offers))

      expect(page).to have_css(".list-toolbar--count",
                               text: I18n.t("custom.list_toolbar.count_of.offers", count: 1, total: 6))

      render_inline(described_class.new(count: 1, kind: :offers))

      expect(page).to have_css(".list-toolbar--count", text: I18n.t("custom.list_toolbar.count.offers", count: 1))
    end

    it "keeps the button Filter and the chosen filters for the script" do
      render_inline(described_class.new(i18n_namespace: "custom.proposals.index", text_search_enabled: true))

      expect(page).to have_css("button.js-list-filter-button[hidden][aria-haspopup='dialog']", visible: :all)
      expect(page).to have_css("ul.js-list-filter-chips[hidden]", visible: :all)
      expect(page).to have_css("button.js-list-filter-reset[hidden]", visible: :all)
    end

    it "renders nothing where it has nothing to offer" do
      render_inline(described_class.new(hide_view_mode_button: true))

      expect(page).not_to have_css(".list-head")
    end
  end

  describe "the switch of the map" do
    let(:map) { { id: "phase-map-panel-1", cookie: "phase_map_collapsed" } }

    it "says which map it shows and whether it is shown" do
      render_inline(described_class.new(map: map))

      expect(page).to have_css("button.js-list-map-switch[aria-controls='phase-map-panel-1'][aria-pressed='true']" \
                               "[data-cookie='phase_map_collapsed']", text: I18n.t("custom.list_toolbar.map"))
    end

    it "is off where the visitor hid the map" do
      with_request_url("/") do
        vc_test_request.cookies["phase_map_collapsed"] = "true"
        render_inline(described_class.new(map: map))
      end

      expect(page).to have_css(".js-list-map-switch[aria-pressed='false']")
    end

    it "stays away without a map" do
      render_inline(described_class.new)

      expect(page).not_to have_css(".js-list-map-switch")
    end
  end

  describe "the button that creates an entry" do
    it "becomes the fixed bar at the bottom of a phone" do
      render_inline(described_class.new) { |toolbar| toolbar.with_action { "Create" } }

      expect(page).to have_css(".list-toolbar .list-toolbar--action.mobile-fixed-on-bottom-action", text: "Create")
    end

    it "is left to the bar the page brings along on a phone" do
      render_inline(described_class.new(action_on_phone: false)) { |toolbar| toolbar.with_action { "Create" } }

      expect(page).to have_css(".list-toolbar--action.hide-on-small-tablet", text: "Create")
      expect(page).not_to have_css(".mobile-fixed-on-bottom-action")
    end
  end
end
