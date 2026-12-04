require "rails_helper"
require "mitmachbox/error"

describe Adm::Projekts::MitmachboxResultsHelper do
  around { |example| I18n.with_locale(:de) { example.run } }

  let(:phase) { create(:mitmachbox_phase) }
  let(:web) { { "source" => "web", "location" => nil, "devices" => [], "count" => 10 } }
  let(:rathaus) { { "source" => "device", "location" => "Rathaus", "devices" => ["MMB-1"], "count" => 1 } }
  let(:results) do
    { "version" => { "languages" => [] }, "basis" => "all",
      "confirmation_counts" => { "all" => 1234, "confirmed" => 56 },
      "channels" => [web, rathaus],
      "languages" => [{ "language" => "de", "count" => 1000 }, { "language" => "tr", "count" => 2 }] }
  end

  def filter(**values)
    Mitmachbox::ResultsFilter.new(**values)
  end

  describe "#mitmachbox_results_path_for" do
    before { assign(:projekt_phase, phase) }

    it "is the tab URL with the parameters of the filter" do
      path = helper.mitmachbox_results_path_for(filter(channel: "web", language: "de", basis: "confirmed"))

      expect(path).to eq mitmachbox_results_adm_projekts_phase_path(phase, channel: "web", language: "de", basis: "confirmed")
    end

    it "is the bare tab URL for an empty filter" do
      expect(helper.mitmachbox_results_path_for(filter)).to eq mitmachbox_results_adm_projekts_phase_path(phase)
    end

    it "applies overrides and drops the default view" do
      current = filter(language: "de", view: "hourly", day: "2026-11-26")

      expect(helper.mitmachbox_results_path_for(current, day: Date.new(2026, 11, 27)))
        .to eq mitmachbox_results_adm_projekts_phase_path(phase, language: "de", view: "hourly", day: "2026-11-27")
      expect(helper.mitmachbox_results_path_for(current, view: "daily", day: nil))
        .to eq mitmachbox_results_adm_projekts_phase_path(phase, language: "de")
    end

    it "encodes a place name with markup" do
      path = helper.mitmachbox_results_path_for(filter(channel: "loc:Foyer <b>1</b>"))

      expect(path).not_to include("<")
      expect(path).to include("%3Cb%3E")
    end
  end

  describe "#mitmachbox_refresh_url" do
    before { assign(:projekt_phase, phase) }

    it "carries the filter, the shown version and the marker of the refresh" do
      url = helper.mitmachbox_refresh_url({ "version" => { "id" => 5 } }, filter(language: "de", view: "hourly", day: "2026-11-26"))

      expect(URI.parse(url).path).to eq helper.mitmachbox_results_path_for(filter)
      expect(Rack::Utils.parse_query(URI.parse(url).query))
        .to eq("language" => "de", "view" => "hourly", "day" => "2026-11-26", "version" => "5", "refresh" => "1")
    end

    it "carries the marker without a filter and without a version" do
      expect(helper.mitmachbox_refresh_url({}, filter)).to eq "#{helper.mitmachbox_results_path_for(filter)}?refresh=1"
    end

    it "keeps the marker out of every other link of the tab" do
      expect(helper.mitmachbox_results_path_for(filter(language: "de"))).not_to include "refresh"
      expect(helper.mitmachbox_results_path_for(filter, view: "hourly", day: "2026-11-26")).not_to include "refresh"
    end
  end

  describe "#mitmachbox_channel_options" do
    it "starts with all channels and labels online and places with their answers" do
      expect(helper.mitmachbox_channel_options(results)).to eq(
        [["Allen Standorten und online", ""], ["Online · 10 Antworten", "web"],
         ["Rathaus (MMB-1) · 1 Antwort", "loc:Rathaus"]]
      )
    end

    it "counts several boxes of a place" do
      many = rathaus.merge("devices" => %w[MMB-1 MMB-2], "count" => 1200)

      expect(helper.mitmachbox_channel_options(results.merge("channels" => [many])).last)
        .to eq ["Rathaus (2 Boxen) · 1.200 Antworten", "loc:Rathaus"]
    end

    it "names boxes without a place and gives them the value loc:" do
      none = rathaus.merge("location" => nil)

      expect(helper.mitmachbox_channel_options(results.merge("channels" => [none])).last)
        .to eq ["Ohne Standort (MMB-1) · 1 Antwort", "loc:"]
    end

    it "leaves out the parentheses for a place without a box" do
      empty = rathaus.merge("devices" => [])

      expect(helper.mitmachbox_channel_options(results.merge("channels" => [empty])).last)
        .to eq ["Rathaus · 1 Antwort", "loc:Rathaus"]
    end
  end

  describe "#mitmachbox_channel_options with a filter" do
    it "keeps the list as is when the filtered channel is listed" do
      expect(helper.mitmachbox_channel_options(results, filter(channel: "loc:Rathaus")))
        .to eq helper.mitmachbox_channel_options(results)
    end

    it "adds a filtered place the platform does not list, by its place name" do
      expect(helper.mitmachbox_channel_options(results, filter(channel: "loc:Alter Markt")).last)
        .to eq ["Alter Markt", "loc:Alter Markt"]
    end

    it "names a filtered place without a name" do
      expect(helper.mitmachbox_channel_options(results, filter(channel: "loc:")).last).to eq ["Ohne Standort", "loc:"]
    end

    it "adds online with no answers when it is filtered but not listed" do
      only_rathaus = results.merge("channels" => [rathaus])

      expect(helper.mitmachbox_channel_options(only_rathaus, filter(channel: "web")).last).to eq ["Online · 0 Antworten", "web"]
    end
  end

  describe "#mitmachbox_live_refresh" do
    let(:now) { Time.utc(2026, 11, 27, 12, 0, 0) }

    it "is active while the survey is live" do
      expect(helper.mitmachbox_live_refresh({ "live_now" => true, "live_from" => nil }, now)).to eq(active: true)
    end

    it "waits for a start within the hour" do
      from = (now + 20.minutes).iso8601

      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => from }, now))
        .to eq(active: false, start_at: from)
      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => (now + 60.minutes).iso8601 }, now)).to be_present
    end

    it "waits a minute after a start that just passed, for the platform's cache" do
      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => (now - 20.seconds).iso8601 }, now)).to be_present
      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => (now - 2.minutes).iso8601 }, now)).to be_nil
    end

    it "is nil for a far start, no start or garbage" do
      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => (now + 61.minutes).iso8601 }, now)).to be_nil
      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => nil }, now)).to be_nil
      expect(helper.mitmachbox_live_refresh({ "live_now" => false, "live_from" => "tomorrow" }, now)).to be_nil
    end
  end

  describe "#mitmachbox_language_options" do
    it "lists the answered languages by name with their answers" do
      expect(helper.mitmachbox_language_options(results, filter)).to eq(
        [["Alle Sprachen", ""], ["Deutsch · 1.000 Antworten", "de"], ["Türkisch · 2 Antworten", "tr"]]
      )
    end

    it "adds a filtered language without answers" do
      expect(helper.mitmachbox_language_options(results, filter(language: "fr")).last).to eq ["Französisch · 0 Antworten", "fr"]
    end

    it "shows the code of a language it has no name for" do
      unknown = results.merge("languages" => [{ "language" => "xx", "count" => 3 }])

      expect(helper.mitmachbox_language_options(unknown, filter).last).to eq ["xx · 3 Antworten", "xx"]
    end
  end

  describe "#mitmachbox_basis_options" do
    it "offers the rule set in the overview first, named, then all and confirmed votes with their numbers" do
      expect(helper.mitmachbox_basis_options(results.merge("basis" => "all"), filter)).to eq(
        [["Wie im Überblick eingestellt (alle Stimmen)", ""], ["Alle Stimmen (1.234)", "all"],
         ["Nur bestätigte (56)", "confirmed"]]
      )
      expect(helper.mitmachbox_basis_options(results.merge("basis" => "confirmed"), filter).first)
        .to eq ["Wie im Überblick eingestellt (nur bestätigte)", ""]
    end

    it "does not name the rule under a basis filter, where the platform reports the filter" do
      confirmed = results.merge("basis" => "confirmed")

      expect(helper.mitmachbox_basis_options(confirmed, filter(basis: "confirmed")).first)
        .to eq ["Wie im Überblick eingestellt", ""]
      expect(helper.mitmachbox_basis_options(results.except("basis"), filter).first)
        .to eq ["Wie im Überblick eingestellt", ""]
    end
  end

  describe "filter visibility" do
    it "shows the channel select only with more than one channel" do
      expect(helper.mitmachbox_show_channel_filter?(results)).to be true
      expect(helper.mitmachbox_show_channel_filter?(results.merge("channels" => [web]))).to be false
    end

    it "shows the language select for version languages, several answered languages or a language filter" do
      single = results.merge("languages" => [{ "language" => "de", "count" => 3 }])

      expect(helper.mitmachbox_show_language_filter?(results, filter)).to be true
      expect(helper.mitmachbox_show_language_filter?(single, filter)).to be false
      expect(helper.mitmachbox_show_language_filter?(single, filter(language: "de"))).to be true
      expect(helper.mitmachbox_show_language_filter?(single.merge("version" => { "languages" => ["tr"] }), filter)).to be true
    end

    it "shows the basis select with confirmed votes, a confirmed basis or a basis filter" do
      none = results.merge("confirmation_counts" => { "all" => 5, "confirmed" => 0 })

      expect(helper.mitmachbox_show_basis_filter?(results, filter)).to be true
      expect(helper.mitmachbox_show_basis_filter?(none, filter)).to be false
      expect(helper.mitmachbox_show_basis_filter?(none.merge("basis" => "confirmed"), filter)).to be true
      expect(helper.mitmachbox_show_basis_filter?(none, filter(basis: "all"))).to be true
    end

    it "shows no basis select while all votes and confirmed votes are the same" do
      same = results.merge("confirmation_counts" => { "all" => 12, "confirmed" => 12 })

      expect(helper.mitmachbox_show_basis_filter?(same, filter)).to be false
      expect(helper.mitmachbox_show_basis_filter?(same.merge("basis" => "confirmed"), filter)).to be false
      expect(helper.mitmachbox_show_basis_filter?(same, filter(basis: "confirmed"))).to be true
    end
  end

  describe "#mitmachbox_few_answers_points" do
    it "is the weight of one answer in percentage points" do
      expect(helper.mitmachbox_few_answers_points(1)).to eq 100
      expect(helper.mitmachbox_few_answers_points(29)).to eq 3
      expect(helper.mitmachbox_few_answers_points(8)).to eq 13
    end
  end

  describe "number formats" do
    it "writes German numbers with a dot for thousands and a comma for decimals" do
      expect(helper.mitmachbox_number(1234)).to eq "1.234"
      expect(helper.mitmachbox_decimal(4.25)).to eq "4,3"
      expect(helper.mitmachbox_decimal(3.0)).to eq "3,0"
    end

    it "writes English numbers the English way" do
      I18n.with_locale(:en) do
        expect(helper.mitmachbox_number(1234)).to eq "1,234"
        expect(helper.mitmachbox_decimal(4.25)).to eq "4.3"
      end
    end
  end

  describe "#mitmachbox_results_error_title" do
    it "explains a survey outside this instance's projects on the tab itself" do
      allow(helper).to receive(:mitmachbox_error_message).and_return("generic")
      foreign = Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project")

      expect(helper.mitmachbox_results_error_title(foreign))
        .to eq I18n.t("adm.projekts.mitmachbox.errors.deployment_foreign_project")
    end

    it "leaves every other error to the general text" do
      allow(helper).to receive(:mitmachbox_error_message).and_return("generic")

      expect(helper.mitmachbox_results_error_title(Mitmachbox::ConnectionError.new)).to eq "generic"
    end
  end
end
