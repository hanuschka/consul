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

    it "tells the source of each place" do
      sources = helper.mitmachbox_evaluation_channels(results).map { |channel| channel[:source] }

      expect(sources).to eq %w[device web device]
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

    it "names one answer, one place, one day and one free text in the singular" do
      stats = { "responses_total" => 1, "responses_device" => 1, "responses_web" => 0, "places_count" => 1,
                "days_count" => 1, "open_text_count" => 1 }

      expect(helper.mitmachbox_evaluation_kpis(stats).map { |tile| tile[:label] }).to eq(
        ["Antwort", "über Boxen", "online", "Erhebungsort", "Tag mit Antworten", "Freitext"]
      )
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

  describe "#mitmachbox_evaluation_rounds" do
    let(:comparison) do
      { "rounds" => [
          { "survey_id" => 7, "round_number" => 1, "title" => "Platz", "period" => ["2026-10-01", "2026-10-14"],
            "days" => 14, "running" => false, "responses_total" => 1200 },
          { "survey_id" => 9, "round_number" => 2, "title" => "Platz – Runde 2", "period" => ["2026-11-01", nil],
            "days" => nil, "running" => true, "responses_total" => 40 }
        ],
        "questions" => [
          { "lineage_key" => "q1", "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
            "rounds" => [
              { "survey_id" => 7, "answered" => 30, "small" => false, "mean" => nil,
                "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 9, "percent" => 30, "delta_pp" => nil },
                              { "lineage_key" => "o2", "label" => "Schlecht", "count" => 21, "percent" => 70, "delta_pp" => nil }] },
              { "survey_id" => 9, "answered" => 8, "small" => true, "mean" => nil,
                "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 3, "percent" => 38, "delta_pp" => 8 },
                              { "lineage_key" => "o2", "label" => "Schlecht", "count" => 5, "percent" => 62, "delta_pp" => -8 }] }
            ] },
          { "lineage_key" => "q2", "prompt" => "Wie wichtig?", "question_type" => "rating",
            "rounds" => [
              { "survey_id" => 7, "answered" => 30, "small" => false, "mean" => 3.0,
                "options" => [{ "lineage_key" => "r1", "label" => "1", "count" => 3, "percent" => 10, "delta_pp" => nil }] },
              { "survey_id" => 9, "answered" => 40, "small" => false, "mean" => 3.4,
                "options" => [{ "lineage_key" => "r1", "label" => "1", "count" => 4, "percent" => 10, "delta_pp" => 0 }] }
            ] },
          { "lineage_key" => "q3", "prompt" => "Was nutzen Sie?", "question_type" => "multiple_choice",
            "rounds" => [
              { "survey_id" => 9, "answered" => 20, "small" => false, "mean" => nil,
                "options" => [{ "lineage_key" => "m1", "label" => "Bank", "count" => 26, "percent" => 130, "delta_pp" => nil },
                              { "lineage_key" => "m2", "label" => "Weg", "count" => 2, "percent" => nil, "delta_pp" => nil }] }
            ] }
        ],
        "not_compared" => 1,
        "hints" => [{ "kind" => "places", "text" => "Erhebungsorte Runde 1: Rathaus" }, { "kind" => "duration", "text" => " " }],
        "representative_note" => "Die Befragungen sind nicht repräsentativ." }
    end
    let(:rounds) { helper.mitmachbox_evaluation_rounds(comparison) }

    it "is nil for a comparison that is not a hash" do
      [nil, "x", []].each { |value| expect(helper.mitmachbox_evaluation_rounds(value)).to be_nil }
    end

    it "writes one legend line per round with the period, the participants and the running mark" do
      expect(rounds[:legend].map { |entry| entry[:text] }).to eq [
        "Runde 1 · 01.10.2026 – 14.10.2026 · 1.200 Antworten",
        "Runde 2 · 01.11.2026 · 40 Antworten · läuft noch"
      ]
      expect(rounds[:legend].map { |entry| entry[:current] }).to eq [false, true]
    end

    it "shows the later end when only that one is known, and leaves the period out when none is" do
      comparison["rounds"][0]["period"] = [nil, "2026-10-14"]
      comparison["rounds"][1]["period"] = [nil, nil]

      expect(rounds[:legend].map { |entry| entry[:text] }).to eq ["Runde 1 · 14.10.2026 · 1.200 Antworten",
                                                                  "Runde 2 · 40 Antworten · läuft noch"]
    end

    it "counts a single answer in the singular" do
      comparison["rounds"][0]["responses_total"] = 1

      expect(rounds[:legend].first[:text]).to eq "Runde 1 · 01.10.2026 – 14.10.2026 · 1 Antwort"
    end

    it "leaves out the period of a malformed date" do
      comparison["rounds"][0]["period"] = ["gestern", 42]

      expect(rounds[:legend].first[:text]).to eq "Runde 1 · 1.200 Antworten"
    end

    it "gives each option one bar per round with the percent as width and the delta in Pp" do
      options = rounds[:questions].first[:options]

      expect(options.map { |option| option[:label] }).to eq %w[Gut Schlecht]
      expect(options.first[:bars]).to eq [
        { round: "Runde 1", stat: "30 %", width: 30, delta: nil, current: false, small: false },
        { round: "Runde 2", stat: "38 %", width: 38, delta: "+8 Pp", current: true, small: true }
      ]
      expect(options.last[:bars].last).to include(stat: "62 %", delta: "−8 Pp")
    end

    it "writes a delta of zero as plus-minus and none for a missing delta" do
      bars = rounds[:questions][1][:options].first[:bars]

      expect(bars.first[:delta]).to be_nil
      expect(bars.last[:delta]).to eq "±0 Pp"
    end

    it "caps the width at 100 and has no width and a dash for a missing percent" do
      bars = rounds[:questions].last[:options].flat_map { |option| option[:bars] }

      expect(bars.first).to include(stat: "130 %", width: 100)
      expect(bars.last).to include(stat: "–", width: 0)
    end

    it "lists the base of each round, the mean with a decimal comma and the tendency" do
      expect(rounds[:questions][0][:meta]).to eq ["Runde 1: n = 30", "Runde 2: n = 8 · nur Tendenz"]
      expect(rounds[:questions][1][:meta]).to eq ["Runde 1: n = 30 · Ø 3,0", "Runde 2: n = 40 · Ø 3,4"]
    end

    it "marks a multiple choice question" do
      expect(rounds[:questions].map { |question| question[:multiple] }).to eq [false, false, true]
    end

    it "knows whether any round is only a tendency" do
      expect(rounds[:small_foot]).to be(true)

      comparison["questions"][0]["rounds"][1]["small"] = false
      expect(helper.mitmachbox_evaluation_rounds(comparison)[:small_foot]).to be(false)
    end

    it "counts the questions that are not compared in singular and plural" do
      expect(rounds[:not_compared]).to eq "Nicht verglichen: 1 Frage, die es nur in dieser Runde gibt"

      comparison["not_compared"] = 3
      expect(helper.mitmachbox_evaluation_rounds(comparison)[:not_compared])
        .to eq "Nicht verglichen: 3 Fragen, die es nur in dieser Runde gibt"

      comparison["not_compared"] = 0
      expect(helper.mitmachbox_evaluation_rounds(comparison)[:not_compared]).to be_nil
    end

    it "passes the hint texts and the representative note through, without blanks" do
      expect(rounds[:hints]).to eq ["Erhebungsorte Runde 1: Rathaus"]
      expect(rounds[:note]).to eq "Die Befragungen sind nicht repräsentativ."
    end

    it "reads a comparison without keys and entries of the wrong kind tolerantly" do
      empty = helper.mitmachbox_evaluation_rounds({})

      expect(empty).to include(legend: [], questions: [], not_compared: nil, small_foot: false, hints: [], note: nil)

      odd = helper.mitmachbox_evaluation_rounds(
        "rounds" => ["x", { "survey_id" => 7 }],
        "questions" => ["y", { "rounds" => ["z", { "survey_id" => 7 }, { "survey_id" => 99 }] }],
        "hints" => ["q"], "not_compared" => "viel"
      )

      expect(odd[:legend].size).to eq 1
      expect(odd[:questions].size).to eq 1
      expect(odd[:questions].first[:options]).to eq []
    end

    it "does not raise on an Array or Hash in a numeric field and counts it as 0" do
      [[1], { "a" => 1 }].each do |value|
        hostile = Marshal.load(Marshal.dump(comparison))
        hostile["rounds"].each { |round| round.merge!("round_number" => value, "responses_total" => value) }
        hostile["questions"].first["rounds"].each do |round|
          round.merge!("answered" => value, "mean" => value)
          round["options"].each { |option| option.merge!("percent" => value, "delta_pp" => value) }
        end
        hostile["not_compared"] = value

        text = helper.mitmachbox_evaluation_rounds(hostile)

        expect(text[:legend].first[:text]).to eq "Runde 0 · 01.10.2026 – 14.10.2026 · 0 Antworten"
        expect(text[:questions].first[:meta]).to eq ["Runde 0: n = 0", "Runde 0: n = 0 · nur Tendenz"]
        expect(text[:questions].first[:options].first[:bars].map { |bar| [bar[:stat], bar[:width], bar[:delta]] })
          .to eq [["–", 0, nil], ["–", 0, nil]]
        expect(text[:not_compared]).to be_nil
      end
    end

    it "reads strings as numbers and does not raise on a Hash for the text fields" do
      comparison["questions"][0]["prompt"] = { "a" => 1 }
      comparison["questions"][0]["rounds"][0]["options"][0]["label"] = [1]
      comparison["rounds"][0]["round_number"] = "3"

      text = helper.mitmachbox_evaluation_rounds(comparison)

      expect(text[:legend].first[:text]).to start_with "Runde 3 ·"
      expect(text[:questions].first[:prompt]).to be_a(String)
    end

    it "takes the sign of the delta from the rounded value" do
      comparison["questions"][1]["rounds"][1]["options"][0]["delta_pp"] = 0.4
      expect(helper.mitmachbox_evaluation_rounds(comparison)[:questions][1][:options].first[:bars].last[:delta]).to eq "±0 Pp"

      comparison["questions"][1]["rounds"][1]["options"][0]["delta_pp"] = -0.4
      expect(helper.mitmachbox_evaluation_rounds(comparison)[:questions][1][:options].first[:bars].last[:delta]).to eq "±0 Pp"

      comparison["questions"][1]["rounds"][1]["options"][0]["delta_pp"] = -0.6
      expect(helper.mitmachbox_evaluation_rounds(comparison)[:questions][1][:options].first[:bars].last[:delta]).to eq "−1 Pp"
    end

    it "uses English copy and a decimal point in English" do
      I18n.with_locale(:en) do
        text = helper.mitmachbox_evaluation_rounds(comparison)

        expect(text[:legend].first[:text]).to eq "Round 1 · 01.10.2026 – 14.10.2026 · 1,200 responses"
        expect(text[:questions][1][:meta].last).to eq "Round 2: n = 40 · mean 3.4"
        expect(text[:questions][0][:options].first[:bars].last[:delta]).to eq "+8 pp"
      end
    end
  end
end
