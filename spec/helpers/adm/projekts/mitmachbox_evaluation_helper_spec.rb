require "rails_helper"

# The display helpers of the Mitmachbox section of the project evaluation, on
# the shape the stored stats have (string keys, nothing the platform did not
# send).
describe Adm::Projekts::MitmachboxEvaluationHelper do
  around { |example| I18n.with_locale(:de, &example) }

  describe "#mitmachbox_evaluation_daily" do
    let(:results) do
      { "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 },
        "hourly" => [{ "hour" => "2026-11-10T09:00", "count" => 1 }, { "hour" => "2026-11-10T10:00", "count" => 2 },
                     { "hour" => "2026-11-13T15:00", "count" => 4 }] }
    end

    it "gives a label and a value for each day of the run, gap days zero" do
      daily = helper.mitmachbox_evaluation_daily(results)

      expect(daily[:labels]).to eq ["Di 10.11.", "Mi 11.11.", "Do 12.11.", "Fr 13.11."]
      expect(daily[:values]).to eq [3, 0, 0, 4]
    end

    it "reaches beyond the 14 days of the platform's window" do
      daily = helper.mitmachbox_evaluation_daily(results.merge("hourly" => [
        { "hour" => "2026-10-01T09:00", "count" => 1 }, { "hour" => "2026-11-27T09:00", "count" => 1 }
      ]))

      expect(daily[:labels].size).to eq 58
      expect(daily[:values].first).to eq 1
      expect(daily[:values].last).to eq 1
    end

    it "is empty without hourly data" do
      expect(helper.mitmachbox_evaluation_daily({})).to eq(labels: [], values: [])
      expect(helper.mitmachbox_evaluation_daily(nil)).to eq(labels: [], values: [])
      expect(helper.mitmachbox_evaluation_daily("hourly" => [])).to eq(labels: [], values: [])
    end

    it "skips malformed entries" do
      daily = helper.mitmachbox_evaluation_daily("hourly" => [nil, "x", { "hour" => "kaputt", "count" => 2 }])

      expect(daily).to eq(labels: [], values: [])
    end
  end

  describe "#mitmachbox_evaluation_hours" do
    let(:report) do
      { "hourly" => { "time_zone" => "Europe/Berlin", "channels" => [
        { "source" => "device", "location" => "Rathaus", "counts" => [0] * 9 + [3] + [0] * 4 + [1] + [0] * 9 },
        { "source" => "device", "location" => "Bahnhof", "counts" => [0] * 9 + [2] + [0] * 14 },
        { "source" => "web", "location" => nil, "counts" => [0] * 20 + [5, 0, 0, 1] },
        { "source" => "sms", "location" => nil, "counts" => [9] * 24 }
      ] } }
    end

    it "labels the 24 hours with Uhr" do
      labels = helper.mitmachbox_evaluation_hours(report)[:labels]

      expect(labels.size).to eq 24
      expect(labels.first).to eq "0 Uhr"
      expect(labels.last).to eq "23 Uhr"
    end

    it "sums the places of each source and ignores a source it does not know" do
      hours = helper.mitmachbox_evaluation_hours(report)

      expect(hours[:device].size).to eq 24
      expect(hours[:device][9]).to eq 5
      expect(hours[:device][14]).to eq 1
      expect(hours[:device].sum).to eq 6
      expect(hours[:web].size).to eq 24
      expect(hours[:web][20]).to eq 5
      expect(hours[:web][23]).to eq 1
      expect(hours[:web].sum).to eq 6
    end

    it "gives 24 zeros per series without a report" do
      hours = helper.mitmachbox_evaluation_hours(nil)

      expect(hours[:device]).to eq([0] * 24)
      expect(hours[:web]).to eq([0] * 24)
    end

    it "reads a count the platform sent short or empty as zero" do
      hours = helper.mitmachbox_evaluation_hours(
        "hourly" => { "channels" => [{ "source" => "web", "counts" => [1, nil, 2] }] }
      )

      expect(hours[:web].first(4)).to eq [1, 0, 2, 0]
    end
  end

  describe "#mitmachbox_evaluation_channels" do
    let(:results) do
      { "channels" => [
        { "source" => "web", "location" => nil, "count" => 10 },
        { "source" => "device", "location" => "Rathaus", "devices" => ["MMB-V2-0007", "MMB-V2-0008"], "count" => 30 },
        { "source" => "device", "location" => nil, "count" => 5 },
        { "source" => "device", "location" => "Leer", "count" => 0 }
      ] }
    end

    it "sorts by answers, most first, and drops places without answers" do
      channels = helper.mitmachbox_evaluation_channels(results)

      expect(channels.map { |channel| channel[:count] }).to eq [30, 10, 5]
    end

    it "labels a place by its name, online as Online and a missing place as Ohne Standort" do
      labels = helper.mitmachbox_evaluation_channels(results).map { |channel| channel[:label] }

      expect(labels[0]).to start_with "Rathaus"
      expect(labels[0]).not_to include("MMB-V2")
      expect(labels[0]).not_to include("Boxen")
      expect(labels[1]).to start_with "Online"
      expect(labels[2]).to start_with "Ohne Standort"
    end

    it "keeps the order of places with the same count" do
      channels = helper.mitmachbox_evaluation_channels(
        "channels" => [
          { "source" => "device", "location" => "Zeta", "count" => 4 },
          { "source" => "device", "location" => "Alpha", "count" => 4 }
        ]
      )

      expect(channels.map { |channel| channel[:label] }).to eq ["Zeta · 4 Antworten", "Alpha · 4 Antworten"]
    end

    it "is empty without channels" do
      expect(helper.mitmachbox_evaluation_channels({})).to eq []
      expect(helper.mitmachbox_evaluation_channels(nil)).to eq []
    end
  end

  describe "#mitmachbox_evaluation_kpis" do
    it "lists the six tiles with German delimiters" do
      stats = { "responses_total" => 1234, "responses_device" => 1000, "responses_web" => 234, "places_count" => 3,
                "days_count" => 12, "open_text_count" => 7 }

      tiles = helper.mitmachbox_evaluation_kpis(stats)

      expect(tiles.map { |tile| tile[:label] }).to eq(
        ["Antworten", "über Boxen", "online", "Erhebungsorte", "Tage mit Antworten", "Freitexte"]
      )
      expect(tiles.map { |tile| tile[:value] }).to eq %w[1.234 1.000 234 3 12 7]
    end

    it "shows zeros for stats without figures" do
      expect(helper.mitmachbox_evaluation_kpis({}).map { |tile| tile[:value] }).to eq(%w[0] * 6)
    end
  end

  describe "#mitmachbox_evaluation_empty_state" do
    it "tells an unlinked phase, a survey without a published version and a survey without answers" do
      expect(helper.mitmachbox_evaluation_empty_state("linked" => false, "responses_total" => 0)).to eq :unlinked
      expect(helper.mitmachbox_evaluation_empty_state({})).to eq :unlinked
      expect(helper.mitmachbox_evaluation_empty_state("linked" => true, "published" => false)).to eq :unpublished
      expect(helper.mitmachbox_evaluation_empty_state("linked" => true, "published" => true, "responses_total" => 0))
        .to eq :no_answers
      expect(helper.mitmachbox_evaluation_empty_state("linked" => true, "published" => true, "responses_total" => 3))
        .to be_nil
    end
  end

  describe "#mitmachbox_evaluation_question" do
    it "fills in the figures the question card reads" do
      question = helper.mitmachbox_evaluation_question(
        "id" => 1, "prompt" => "Wie?", "options" => [{ "id" => 2, "label" => "Gut", "count" => 3 }]
      )

      expect(question["answered"]).to eq 0
      expect(question["reached"]).to eq 0
      expect(question["options"].first).to include(
        "count" => 3, "position" => 0, "count_by_source" => { "device" => 0, "web" => 0 }
      )
    end

    it "has no options for a question without them" do
      expect(helper.mitmachbox_evaluation_question("id" => 1)["options"]).to eq []
    end
  end

  describe "#mitmachbox_evaluation_language_shares" do
    it "lists the share of each language" do
      results = { "version" => { "languages" => ["tr"] },
                  "languages" => [{ "language" => "de", "count" => 30 }, { "language" => "tr", "count" => 10 }] }

      expect(helper.mitmachbox_evaluation_language_shares(results)).to eq ["Deutsch 75 %", "Türkisch 25 %"]
    end

    it "is empty for a survey answered in one language only" do
      results = { "languages" => [{ "language" => "de", "count" => 30 }] }

      expect(helper.mitmachbox_evaluation_language_shares(results)).to eq []
      expect(helper.mitmachbox_evaluation_language_shares(nil)).to eq []
    end
  end

  describe "#mitmachbox_wordcloud_size" do
    it "gives the most frequent word the largest step and the rarest the smallest" do
      expect(helper.mitmachbox_wordcloud_size(9, 9)).to eq 5
      expect(helper.mitmachbox_wordcloud_size(1, 9)).to eq 1
      expect(helper.mitmachbox_wordcloud_size(5, 9)).to eq 3
    end

    it "gives the step 1 when every word has the count 1" do
      expect(helper.mitmachbox_wordcloud_size(1, 1)).to eq 1
    end

    it "stays within 1 to 5 for odd input" do
      expect(helper.mitmachbox_wordcloud_size(0, 4)).to eq 1
      expect(helper.mitmachbox_wordcloud_size(12, 4)).to eq 5
    end
  end

  describe "#mitmachbox_evaluation_open_responses" do
    let(:results) do
      { "questions" => [
        { "id" => 11, "prompt" => "Was fehlt?", "open_answer_count" => 25 },
        { "id" => 12, "prompt" => "Ohne Freitext", "open_answer_count" => 0 },
        { "id" => 13, "prompt" => "Zu wenige", "open_answer_count" => 4 }
      ] }
    end
    let(:report) do
      { "open_answer_wordclouds" => [
        { "question_id" => 11, "wordcloud" => { "words" => [{ "word" => "Bank", "count" => 8 }, { "word" => "Baum", "count" => 1 }],
                                                "text_count" => 25, "german_only" => true, "too_few" => false } },
        { "question_id" => 13, "wordcloud" => { "words" => [], "text_count" => 4, "too_few" => true } }
      ] }
    end

    it "lists the questions with free texts, the words in order with their size and the hint" do
      lists = helper.mitmachbox_evaluation_open_responses(results, report)

      expect(lists.map { |entry| entry[:id] }).to eq [11, 13]
      expect(lists.first[:count]).to eq 25
      expect(lists.first[:wordcloud]).to eq(words: [{ word: "Bank", size: 5 }, { word: "Baum", size: 1 }], hint: :german_only)
      expect(lists.last[:wordcloud]).to eq(words: [], hint: :too_few)
    end

    it "derives too few from the 20 texts when the platform sends no flag" do
      lists = helper.mitmachbox_evaluation_open_responses(results, {})

      expect(lists.map { |entry| entry[:wordcloud][:hint] }).to eq [nil, :too_few]
    end

    it "reads missing and malformed data as empty" do
      expect(helper.mitmachbox_evaluation_open_responses(nil, nil)).to eq []
      expect(helper.mitmachbox_evaluation_open_responses({ "questions" => ["x", nil] }, { "open_answer_wordclouds" => "x" })).to eq []
    end

    it "carries no text, only the aggregated words" do
      cloud = { "question_id" => 11, "wordcloud" => { "words" => [{ "word" => "Bank", "count" => 2, "texts" => ["GEHEIM"] }],
                                                     "sample" => ["GEHEIM"] } }

      list = helper.mitmachbox_evaluation_open_responses(results, "open_answer_wordclouds" => [cloud])

      expect(list.first[:wordcloud][:words]).to eq [{ word: "Bank", size: 5 }]
      expect(list.to_s).not_to include("GEHEIM")
    end
  end

  describe "the cross tab helpers" do
    let(:results) do
      { "questions" => [
        { "id" => 11, "prompt" => "Gefällt der Platz?", "question_type" => "single_choice" },
        { "id" => 12, "prompt" => "Wie alt sind Sie?", "question_type" => "single_choice" },
        { "id" => 13, "prompt" => "Was nutzen Sie?", "question_type" => "multiple_choice" },
        { "id" => 14, "prompt" => "Wie wichtig?", "question_type" => "rating" },
        { "id" => 15, "prompt" => "Was fehlt?", "question_type" => "free_text" },
        { "id" => 16, "prompt" => "Ohne Schlüssel", "question_type" => "single_choice" }
      ] }
    end
    let(:report) do
      { "questions" => [
        { "id" => 11, "lineage_key" => "k-11", "demographic" => false },
        { "id" => 12, "lineage_key" => "k-12", "demographic" => true },
        { "id" => 13, "lineage_key" => "k-13", "demographic" => false },
        { "id" => 14, "lineage_key" => "k-14", "demographic" => false },
        { "id" => 15, "lineage_key" => "k-15", "demographic" => false }
      ] }
    end

    describe "#mitmachbox_crosstab_question_options" do
      it "lists the choice questions with a lineage key as [prompt, key]" do
        expect(helper.mitmachbox_crosstab_question_options(report, results)).to eq(
          [["Gefällt der Platz?", "k-11"], ["Wie alt sind Sie?", "k-12"], ["Was nutzen Sie?", "k-13"]]
        )
      end

      it "is empty without a report or results" do
        expect(helper.mitmachbox_crosstab_question_options(nil, nil)).to eq []
        expect(helper.mitmachbox_crosstab_question_options({}, results)).to eq []
        expect(helper.mitmachbox_crosstab_question_options(report, { "questions" => ["x"] })).to eq []
      end
    end

    describe "#mitmachbox_crosstab_by_options" do
      it "starts with the place, then the demographic questions, then the others, labelled by prompt" do
        expect(helper.mitmachbox_crosstab_by_options(report, results)).to eq(
          [["Erhebungsort", "channel"], ["Wie alt sind Sie?", "k-12"], ["Gefällt der Platz?", "k-11"],
           ["Was nutzen Sie?", "k-13"]]
        )
      end

      it "offers only the place without choice questions" do
        expect(helper.mitmachbox_crosstab_by_options(nil, nil)).to eq [["Erhebungsort", "channel"]]
      end
    end

    describe "#mitmachbox_crosstab_pairs" do
      it "lists the pairs of the tables shown, not the dropped ones" do
        report = { "pinned_crosstabs" => [{ "question" => "gone", "by" => "channel" }],
                   "crosstabs" => [{ "question" => "k-11", "by" => "channel" }, { "by" => "x" }, "x"] }

        expect(helper.mitmachbox_crosstab_pairs(report)).to eq [{ question: "k-11", by: "channel" }]
      end
    end

    describe "#mitmachbox_evaluation_crosstab" do
      let(:table) do
        { "question" => "k-11", "by" => "channel", "question_prompt" => "Gefällt der Platz?", "by_label" => "Erhebungsort",
          "options" => [{ "id" => 1, "label" => "Gut" }, { "id" => 2, "label" => "Schlecht" }],
          "rows" => [{ "key" => "web", "label" => "Online", "n" => 9, "counts" => [3, 6] },
                     { "key" => "loc", "label" => "Rathaus", "n" => 10, "counts" => [5, 5] }] }
      end

      it "builds the title, headers, rounded shares and the small-group mark" do
        crosstab = helper.mitmachbox_evaluation_crosstab(table)

        expect(crosstab[:title]).to eq "Gefällt der Platz? nach Erhebungsort"
        expect(crosstab[:headers]).to eq %w[Gut Schlecht]
        expect(crosstab[:rows]).to eq(
          [{ label: "Online", n: 9, small: true, cells: [33, 67] }, { label: "Rathaus", n: 10, small: false, cells: [50, 50] }]
        )
        expect(crosstab[:highlight]).to be_nil
      end

      it "names the place by its own word, whatever label the platform sends" do
        expect(helper.mitmachbox_evaluation_crosstab(table.merge("by_label" => "Place"))[:title]).to end_with "nach Erhebungsort"
      end

      it "labels a question feature with the label of the platform" do
        crosstab = helper.mitmachbox_evaluation_crosstab(table.merge("by" => "k-12", "by_label" => "Wie alt sind Sie?"))

        expect(crosstab[:title]).to eq "Gefällt der Platz? nach Wie alt sind Sie?"
      end

      it "writes the largest difference as a sentence" do
        highlight = { "option_label" => "Gut", "high" => { "label" => "Online", "percent" => 80 },
                      "low" => { "label" => "Rathaus", "percent" => 40 } }

        expect(helper.mitmachbox_evaluation_crosstab(table.merge("highlight" => highlight))[:highlight]).to eq(
          "Größter Unterschied: Gut, Online 80 % gegenüber Rathaus 40 %"
        )
      end

      it "reads a half-filled highlight and a table without keys as empty" do
        expect(helper.mitmachbox_evaluation_crosstab(table.merge("highlight" => { "high" => {} }))[:highlight]).to be_nil
        expect(helper.mitmachbox_evaluation_crosstab(nil)).to include(headers: [], rows: [], highlight: nil)
        expect(helper.mitmachbox_evaluation_crosstab("x")).to include(headers: [], rows: [])
      end

      it "gives a group without counts zero shares and never divides by zero" do
        crosstab = helper.mitmachbox_evaluation_crosstab(
          table.merge("rows" => [{ "label" => "Leer", "n" => 0 }, { "label" => "Ohne", "n" => 12 }])
        )

        expect(crosstab[:rows].map { |row| row[:cells] }).to eq [[0, 0], [0, 0]]
      end
    end

    describe "#mitmachbox_crosstab_picker?" do
      let(:stats) do
        { "linked" => true, "published" => true, "responses_total" => 5, "results" => results, "report" => report }
      end

      it "is true when there are answers and a choice question" do
        expect(helper.mitmachbox_crosstab_picker?(stats)).to be true
      end

      it "is false without answers, a version, a link, a question or stats" do
        expect(helper.mitmachbox_crosstab_picker?(stats.merge("responses_total" => 0))).to be false
        expect(helper.mitmachbox_crosstab_picker?(stats.merge("published" => false))).to be false
        expect(helper.mitmachbox_crosstab_picker?(stats.merge("linked" => false))).to be false
        expect(helper.mitmachbox_crosstab_picker?(stats.merge("report" => {}))).to be false
        expect(helper.mitmachbox_crosstab_picker?(nil)).to be false
      end
    end

    describe "#mitmachbox_crosstab_frame_id" do
      it "has one id per phase and takes nothing but its number" do
        expect(helper.mitmachbox_crosstab_frame_id(31)).to eq "mitmachbox-crosstab-preview-31"
        expect(helper.mitmachbox_crosstab_frame_id("31<x>")).to eq "mitmachbox-crosstab-preview-31"
      end
    end
  end
end
