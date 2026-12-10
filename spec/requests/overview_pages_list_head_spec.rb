require "rails_helper"

# Every overview page carries the head of its list as on the Vorhabenliste (Tobias,
# 05.12.2026): one bar on its own over the width of the page, right below the introduction,
# above the map and the columns. A map stands behind the switch "Karte" of the bar.
describe "The head of the list on the overview pages", type: :request do
  include_context "with every process switched on"

  let(:document) { Nokogiri::HTML(response.body) }
  let(:head) { document.at_css("main > .list-head.js-list-head") }

  before { set_setting("extended_feature.general.enable_investments_overview", true) }

  # A new instance shows the introduction on every overview: the two switches that were off
  # from the start are on like the others (Tobias, 05.12.2026). A running instance keeps what
  # it has stored, Setting.add_new_settings writes only keys that are missing.
  it "switches the introduction on from the start, also for deficiency reports and ideas" do
    expect(Setting.defaults.slice(:"deficiency_reports.intro_text", :"ideas.intro_text",
                                  :"extended_feature.proposals.intro_text_for_proposals",
                                  :"extended_feature.debates.intro_text_for_debates",
                                  :"extended_feature.polls.intro_text_for_polls").values).to all(be true)

    Setting["ideas.intro_text"] = nil
    Setting.add_new_settings

    expect(Setting["ideas.intro_text"]).to be_blank
  end

  # Title and introduction come from one building block (Resources::List::PageHeadComponent),
  # the search of the bar is named the same wherever it stands (Tobias, 05.12.2026).
  shared_examples "the head of an overview page" do
    it "names the page in the browser tab" do
      expect(document.at_css("title").text.split("|").first.strip).to be_present
    end

    # The introduction explains the page, the card "Information" stands only where the editors
    # wrote a text of their own into it (Tobias, 05.12.2026).
    it "shows no card Information in the side column while the editors wrote none" do
      titles = document.css(".sidebar .sidebar-card--title-text").map { |title| title.text.strip }

      expect(titles).not_to include(I18n.t("custom.common.information"))
    end

    it "starts with the title and, in the column of the list, the introduction" do
      expect(document.css("main h1").size).to eq 1
      expect(document.at_css("main > h1.padding-on-mobile")).to be_present
      expect(document.at_css("main > h1 + .flex-layout.hide-on-mobile > .main-column > .resource-page--intro-text"))
        .to be_present
      expect(document.css("main .resource-page--intro-text").size).to eq 1
    end
  end

  shared_examples "a head on its own above the columns" do |kind|
    it "stands once, outside the list and before its columns" do
      expect(response).to have_http_status(:ok)
      expect(document.css("main .js-list-head").size).to eq 1
      expect(head).to be_present
      expect(document.at_css(".js-resources-list .js-list-head")).to be_nil
      expect(document.at_css("main > .list-head ~ .flex-layout .main-column")).to be_present
    end

    it "tells the number of entries" do
      expect(head.at_css(".list-toolbar--count").text.strip)
        .to eq I18n.t("custom.list_toolbar.count.#{kind}", count: 0)
    end
  end

  shared_examples "a map behind the switch of the head" do |name|
    let(:panel_id) { "#{name.to_s.dasherize}-map-panel" }
    let(:cookie) { "#{name}_map_collapsed" }

    it "shows the map until the visitor hides it" do
      button = head.at_css("button.js-list-map-switch")

      expect(button["aria-controls"]).to eq panel_id
      expect(button["aria-pressed"]).to eq "true"
      expect(button["data-cookie"]).to eq cookie
      expect(document.at_css("main > .list-head + ##{panel_id}.js-list-map-panel:not([hidden]) [data-map]"))
        .to be_present
    end

    it "keeps the map hidden for a visitor who hid it" do
      cookies[cookie] = "true"
      get path

      expect(Nokogiri::HTML(response.body).at_css("##{panel_id}[hidden] [data-map]")).to be_present
      expect(Nokogiri::HTML(response.body).at_css("button.js-list-map-switch")["aria-pressed"]).to eq "false"
    end
  end

  # The search names what it searches: the fixed name of the list, or "Beiträge" where the
  # backend can rename the module (the Mängelmelder).
  {
    projekts: [:projekts, true, :projekts],
    proposals: [:contributions, true, :proposals],
    deficiency_reports: [:reports, true, :contributions],
    investments: [:contributions, true, :proposals],
    ideas: [:contributions, true, :ideas],
    polls: [:polls, false, :polls],
    debates: [:contributions, false, :debates]
  }.each do |name, (kind, map, search)|
    describe "of #{name}" do
      let(:path) { public_send("#{name}_path") }

      before { get path }

      it_behaves_like "a head on its own above the columns", kind
      it_behaves_like "a map behind the switch of the head", name if map

      it_behaves_like "the head of an overview page"

      it "names what the search searches, in the field and for a screen reader" do
        field = head.at_css(".list-toolbar--search input[name='search']")
        text = I18n.t("custom.list_toolbar.search_placeholder.#{search}")

        expect(field["placeholder"]).to eq text
        expect(field["aria-label"]).to eq text
      end

      it "offers the search and the switch between the views" do
        modes = head.css(".js-resource-list-switch-view[role=group] button.js-resource-list-view-option")
                    .map { |button| button["data-view-mode"] }

        expect(head.at_css(".list-toolbar--search form.js-text-search-form")).to be_present
        expect(modes).to eq(name == :debates ? %w[tiles rows] : %w[tiles rows table])
        expect(head.at_css("button.js-list-map-switch")).to be_nil unless map
      end

      it "opens the tiles and presses their button" do
        pressed = head.css(".js-resource-list-view-option[aria-pressed=true]")

        expect(pressed.map { |button| button["data-view-mode"] }).to eq %w[tiles]
        expect(head["class"].split).to include("-view-tiles")
        expect(head["data-view-cookie"]).to eq "resources_view"
      end
    end
  end

  # The button to create stands at the end of the bar like on the offers and in the phase of
  # proposals, on a phone in the bar at the bottom, and nowhere else outside the empty list
  # (Tobias, 05.12.2026).
  describe "the button to create" do
    def buttons_outside_the_empty_list(text)
      document.css("main a, main button").select do |button|
        button.text.strip == text && button.ancestors(".js-list-empty").empty?
      end
    end

    it "stands at the end of the bar of the ideas" do
      get ideas_path

      expect(head.at_css(".list-toolbar--action.mobile-fixed-on-bottom-action a[href='#{new_idea_path}']"))
        .to be_present
      expect(buttons_outside_the_empty_list(I18n.t("ideas.index.sidebar.button_new")).size).to eq 1
    end

    it "stands at the end of the bar of the deficiency reports" do
      set_setting("deficiency_reports.show_create_report_button", true)
      set_setting("deficiency_reports.create_cta", "Report something now")

      get deficiency_reports_path

      expect(head.at_css(".list-toolbar--action.mobile-fixed-on-bottom-action", text: "Report something now"))
        .to be_present
      expect(buttons_outside_the_empty_list("Report something now").size).to eq 1
    end

    it "stays away from the deficiency reports while nobody may report" do
      set_setting("deficiency_reports.show_create_report_button", false)

      get deficiency_reports_path

      expect(head.at_css(".list-toolbar--action")).to be_nil
    end
  end

  describe "of events" do
    before { get projekt_events_path }

    it_behaves_like "a head on its own above the columns", :events
    it_behaves_like "the head of an overview page"

    it "offers the choice of the time, the search and the switch between tiles and calendar" do
      expect(head["class"]).not_to include("-without-search")
      expect(head.at_css(".list-toolbar--search input[name='search']")["placeholder"])
        .to eq I18n.t("custom.list_toolbar.search_placeholder.events")
      expect(head.css("a[href*='filter=']").map { |link| link["href"][/filter=(\w+)/, 1] })
        .to match_array(%w[incoming all past])
      expect(head.css(".js-resource-list-view-option").map { |option| option["data-view-mode"] })
        .to eq %w[tiles calendar]
      expect(head.at_css(".js-resource-list-view-option[aria-pressed='true']")["data-view-mode"]).to eq "tiles"
      expect(head["data-view-cookie"]).to eq "events_view"
      expect(document.at_css(".resources-list--actions")).to be_nil
    end
  end
end
