require "rails_helper"

describe Resources::List::ToolbarComponent, type: :component do
  describe "the switch between tiles and rows" do
    it "is one button with a half for each view" do
      render_inline(described_class.new)

      expect(page).to have_css("button[type='button'].js-resource-list-switch-view-button", count: 1)
      expect(page).to have_css(".js-resource-list-switch-view-button [data-view-mode='tiles'] i[aria-hidden='true']")
      expect(page).to have_css(".js-resource-list-switch-view-button [data-view-mode='list'] i[aria-hidden='true']")
    end

    it "is named after the view it leads to" do
      render_inline(described_class.new(wide: false))

      to_list = I18n.t("custom.accessibility.shared.switch-view-button.to-list")
      expect(page).to have_css(".js-resource-list-switch-view-button[aria-label='#{to_list}'][title='#{to_list}']")

      render_inline(described_class.new(wide: true))

      to_tile = I18n.t("custom.accessibility.shared.switch-view-button.to-tile")
      expect(page).to have_css(".js-resource-list-switch-view-button[aria-label='#{to_tile}'][title='#{to_tile}']")
    end

    it "carries both names, so the script can rename it after a switch" do
      render_inline(described_class.new)

      button = page.find(".js-resource-list-switch-view-button")
      expect(button["data-label-to-list"]).to eq I18n.t("custom.accessibility.shared.switch-view-button.to-list")
      expect(button["data-label-to-tile"]).to eq I18n.t("custom.accessibility.shared.switch-view-button.to-tile")
    end

    it "stays away where the list has one view only" do
      render_inline(described_class.new(hide_view_mode_button: true, text_search_enabled: true,
                                        i18n_namespace: "custom.proposals.index"))

      expect(page).not_to have_css(".js-resource-list-switch-view-button")
    end
  end

  describe "the bar" do
    it "is one card with the search, the number of entries beside it and the controls" do
      render_inline(described_class.new(i18n_namespace: "custom.proposals.index", text_search_enabled: true,
                                        count: 6, kind: :contributions))

      expect(page).to have_css(".list-head.js-list-head > .list-toolbar .list-toolbar--search[role='search']")
      expect(page).to have_css(".list-head > .list-toolbar .list-toolbar--controls .js-resource-list-switch-view-button")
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
      expect(field["aria-label"]).to eq I18n.t("custom.accessibility.search.search_input.aria-label")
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
