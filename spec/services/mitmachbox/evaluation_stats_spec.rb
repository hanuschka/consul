require "rails_helper"

# The stored statistics of a Mitmachbox phase: counts, a whitelisted copy of the
# platform's results and report, never a free text.
describe Mitmachbox::EvaluationStats do
  let(:phase) { create(:mitmachbox_phase) }
  let(:survey_id) { phase.mitmachbox_survey_id }

  let(:question) do
    { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
      "required" => true, "answered" => 40, "reached" => 40, "open_answer_count" => 4, "secret" => "x",
      "options" => [
        { "id" => 111, "position" => 1, "label" => "Gut", "open_answer" => false, "count" => 30,
          "count_by_source" => { "device" => 20, "web" => 10, "kiosk" => 1 }, "texts" => ["Max Mustermann"] },
        { "id" => 112, "position" => 2, "label" => "Sonstiges", "open_answer" => true, "count" => 4,
          "count_by_source" => { "device" => 4, "web" => 0 } }
      ] }
  end
  let(:second_question) do
    { "id" => 12, "position" => 2, "prompt" => "Was fehlt?", "question_type" => "multiple_choice",
      "required" => false, "answered" => 10, "reached" => 40, "open_answer_count" => 3, "options" => [] }
  end

  let(:results) do
    { "version" => { "id" => 5, "version_number" => 2, "published_at" => "2026-11-20T08:00:00Z",
                     "languages" => %w[de en], "internal_note" => "x" },
      "basis" => "all", "confirmation_counts" => { "all" => 40, "confirmed" => 0 },
      "responses_total" => 40, "responses_total_by_source" => { "device" => 30, "web" => 10 },
      "first_captured_at" => "2026-11-14T09:30:00Z", "last_captured_at" => "2026-11-27T13:10:00Z",
      "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 },
      "hourly" => [{ "hour" => "2026-11-10T09:00", "count" => 3, "extra" => 1 },
                   { "hour" => "2026-11-12T14:00", "count" => 2 }, { "hour" => "2026-11-27T10:00", "count" => 35 }],
      "channels" => [
        { "source" => "web", "location" => nil, "devices" => [], "count" => 10 },
        { "source" => "device", "location" => "Rathaus", "devices" => ["MMB-V2-0007"], "count" => 25 },
        { "source" => "device", "location" => "Bibliothek", "devices" => ["MMB-V2-0008"], "count" => 5 },
        { "source" => "device", "location" => "Marktplatz", "devices" => [], "count" => 0 }
      ],
      "languages" => [{ "language" => "de", "count" => 35 }, { "language" => "en", "count" => 5 },
                      { "language" => "fr", "count" => 0 }],
      "questions" => [question, second_question], "live_now" => false }
  end

  let(:crosstab) do
    { "question" => "q1", "by" => "channel", "question_id" => 11, "question_prompt" => "Wie gefällt Ihnen der Platz?",
      "multiple_choice" => false, "by_label" => "Erhebungsort",
      "options" => [{ "id" => 111, "label" => "Gut", "count" => 9 }],
      "rows" => [{ "key" => "loc:rathaus", "label" => "Mitmachbox · Rathaus", "n" => 25, "counts" => [20],
                   "sample" => ["Max Mustermann"] }],
      "highlight" => { "option_id" => 111, "option_label" => "Gut", "extra" => "x",
                       "high" => { "key" => "loc:rathaus", "label" => "Rathaus", "count" => 20, "n" => 25,
                                  "percent" => 80, "note" => "x" },
                       "low" => { "key" => "web", "label" => "Online", "count" => 1, "n" => 10,
                                 "percent" => 10 } },
      "internal" => "x" }
  end

  let(:report) do
    { "generated_at" => "2026-11-27T13:20:00Z", "results" => results,
      "hourly" => { "time_zone" => "Europe/Berlin",
                    "channels" => [{ "source" => "device", "location" => "Rathaus", "counts" => [0] * 24, "x" => 1 }] },
      "settings" => { "pinned_crosstabs" => [{ "question" => "q1", "by" => "channel" }], "max_pinned" => 4 },
      "crosstabs" => [crosstab], "crosstabs_removed" => 2,
      "insights" => [{ "text" => "Max Mustermann wohnt in der Hauptstraße" }],
      "themes" => [{ "label" => "Parken", "quotes" => ["Max Mustermann"] }],
      "project" => { "id" => 1, "page_published" => true },
      "runs" => [{ "id" => 3, "kind" => "themes" }],
      "open_answers" => [{ "question_id" => 11, "count" => 4, "texts" => [{ "text" => "Max Mustermann" }] }],
      "open_answer_counts" => [{ "question_id" => 11, "count" => 4 }],
      "open_answer_wordclouds" => [
        { "question_id" => 11,
          "wordcloud" => { "words" => [{ "word" => "Bank", "count" => 5, "texts" => ["Max Mustermann"] }],
                           "text_count" => 22, "german_only" => true, "too_few" => false, "sample" => ["Max"] } }
      ],
      "questions" => [{ "id" => 11, "lineage_key" => "q1", "condition" => nil, "demographic" => "age",
                        "random_position" => false, "random_options" => false }],
      "comparison" => comparison }
  end

  let(:comparison) do
    { "rounds" => [
        { "survey_id" => 7, "round_number" => 1, "title" => "Marktplatz", "period" => ["2026-10-01", "2026-10-14"],
          "days" => 14, "running" => false, "responses_total" => 30, "foo" => "x" },
        { "survey_id" => 9, "round_number" => 2, "title" => "Marktplatz – Runde 2", "period" => ["2026-11-01", nil],
          "days" => nil, "running" => true, "responses_total" => 40 }
      ],
      "questions" => [
        { "lineage_key" => "q1", "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
          "extra" => "x",
          "rounds" => [
            { "survey_id" => 7, "answered" => 30, "small" => false, "mean" => nil, "foo" => 1,
              "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 15, "percent" => 50,
                              "delta_pp" => nil, "texts" => ["Max Mustermann"] }] },
            { "survey_id" => 9, "answered" => 40, "small" => false, "mean" => 3.4,
              "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 26, "percent" => 65,
                              "delta_pp" => 15 }] }
          ] }
      ],
      "not_compared" => 2,
      "hints" => [{ "kind" => "places", "text" => "Erhebungsorte Runde 1: Rathaus", "secret" => "x" }],
      "representative_note" => "Die Befragungen sind nicht repräsentativ.", "extra" => "x" }
  end

  let(:results_resource) { instance_double(Mitmachbox::Resources::Results, find: results) }
  let(:reports_resource) { instance_double(Mitmachbox::Resources::Reports, find: report) }
  let(:client) { instance_double(Mitmachbox::Client, results: results_resource, reports: reports_resource) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  def stats
    described_class.call(phase)
  end

  describe "a phase without a survey" do
    let(:phase) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }

    it "is unlinked and does not call the platform" do
      expect(stats).to eq(linked: false, responses_total: 0)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end

  describe "an instance without Mitmachbox configured" do
    it "is unlinked and does not call the platform" do
      allow(Mitmachbox).to receive(:configured?).and_return(false)

      expect(stats).to eq(linked: false, responses_total: 0)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end

  describe "a survey without a published version" do
    it "is empty when the results answer 404" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

      expect(stats).to eq(linked: true, published: false, responses_total: 0)
    end

    it "is empty when the report answers 404" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

      expect(stats).to eq(linked: true, published: false, responses_total: 0)
    end

    it "is empty when the results carry no version" do
      allow(results_resource).to receive(:find).and_return(results.merge("version" => nil))

      expect(stats).to eq(linked: true, published: false, responses_total: 0)
    end
  end

  describe "other API errors" do
    it "are raised" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new("down"))

      expect { stats }.to raise_error(Mitmachbox::ConnectionError)
    end

    it "are raised for a server error of the report" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 500))

      expect { stats }.to raise_error(Mitmachbox::ApiError)
    end
  end

  describe "the counts" do
    it "reads the survey and the totals by source" do
      expect(stats).to include(linked: true, published: true, survey_id: survey_id,
                               responses_total: 40, responses_device: 30, responses_web: 10)
    end

    it "counts the places with at least one answer, online as one of them" do
      expect(stats[:places_count]).to eq(3)
    end

    it "counts online alone as one place" do
      online_only = results.merge("channels" => [
                                    { "source" => "web", "location" => nil, "devices" => [], "count" => 4 },
                                    { "source" => "device", "location" => "A", "devices" => [], "count" => 0 }
                                  ])
      allow(results_resource).to receive(:find).and_return(online_only)

      expect(stats[:places_count]).to eq(1)
    end

    it "counts the days with answers over the whole run, not the 14-day window" do
      expect(stats[:days_count]).to eq(3)
    end

    it "counts the languages with answers" do
      expect(stats[:languages_count]).to eq(2)
    end

    it "sums the free texts of all questions" do
      expect(stats[:open_text_count]).to eq(7)
    end

    it "counts zero entries as nothing" do
      empty = results.merge("responses_total" => 0, "responses_total_by_source" => {},
                            "daily" => { "from" => "2026-11-14", "to" => "2026-11-14", "counts" => [0] }, "hourly" => [],
                            "channels" => [{ "source" => "device", "location" => "A", "devices" => [], "count" => 0 }],
                            "languages" => [{ "language" => "de", "count" => 0 }], "questions" => [])
      allow(results_resource).to receive(:find).and_return(empty)

      expect(stats).to include(responses_total: 0, responses_device: 0, responses_web: 0, places_count: 0,
                               days_count: 0, languages_count: 0, open_text_count: 0)
    end
  end

  describe "the results copy" do
    it "keeps only the whitelisted keys" do
      copy = stats[:results]

      expect(copy.keys).to match_array(%i[version responses_total responses_total_by_source first_captured_at
                                          last_captured_at daily hourly channels languages questions])
      expect(copy[:version]).to eq(id: 5, version_number: 2, published_at: "2026-11-20T08:00:00Z",
                                   languages: %w[de en])
      expect(copy[:responses_total_by_source]).to eq(device: 30, web: 10)
      expect(copy[:hourly]).to eq([{ hour: "2026-11-10T09:00", count: 3 }, { hour: "2026-11-12T14:00", count: 2 },
                                   { hour: "2026-11-27T10:00", count: 35 }])
      expect(copy[:daily][:counts].size).to eq(14)
      expect(copy[:channels].first.keys).to match_array(%i[source location count])
      expect(copy[:languages].first).to eq(language: "de", count: 35)
    end

    it "drops unknown question and option keys" do
      first = stats[:results][:questions].first

      expect(first.keys).to match_array(%i[id position prompt question_type required answered reached
                                           open_answer_count options])
      expect(first[:options].first.keys).to match_array(%i[id position label open_answer count count_by_source])
      expect(first[:options].first[:count_by_source]).to eq(device: 20, web: 10)
    end

    it "keeps the languages of the version only when they are a list, as strings" do
      allow(results_resource).to receive(:find).and_return(
        results.merge("version" => results["version"].merge("languages" => "de"))
      )

      expect(stats[:results][:version][:languages]).to eq([])
    end

    it "keeps the capture times only when they are strings" do
      allow(results_resource).to receive(:find).and_return(
        results.merge("first_captured_at" => { "x" => 1 }, "last_captured_at" => 5)
      )

      expect(stats[:results]).to include(first_captured_at: nil, last_captured_at: nil)
    end

    it "keeps an unknown question type as sent" do
      allow(results_resource).to receive(:find).and_return(
        results.merge("questions" => [question.merge("question_type" => "hologram")])
      )

      expect(stats[:results][:questions].first[:question_type]).to eq("hologram")
    end
  end

  describe "the report copy" do
    it "keeps only the whitelisted keys" do
      expect(stats[:report].keys).to match_array(%i[hourly crosstabs crosstabs_removed pinned_crosstabs
                                                    max_pinned questions open_answer_wordclouds comparison])
    end

    describe "the round comparison" do
      it "keeps exactly the named keys at every level" do
        expect(stats[:report][:comparison]).to eq(
          rounds: [
            { survey_id: 7, round_number: 1, title: "Marktplatz", period: ["2026-10-01", "2026-10-14"], days: 14,
              running: false, responses_total: 30 },
            { survey_id: 9, round_number: 2, title: "Marktplatz – Runde 2", period: ["2026-11-01", nil], days: nil,
              running: true, responses_total: 40 }
          ],
          questions: [
            { lineage_key: "q1", prompt: "Wie gefällt Ihnen der Platz?", question_type: "single_choice",
              rounds: [
                { survey_id: 7, answered: 30, small: false, mean: nil,
                  options: [{ lineage_key: "o1", label: "Gut", count: 15, percent: 50, delta_pp: nil }] },
                { survey_id: 9, answered: 40, small: false, mean: 3.4,
                  options: [{ lineage_key: "o1", label: "Gut", count: 26, percent: 65, delta_pp: 15 }] }
              ] }
          ],
          not_compared: 2,
          hints: [{ kind: "places", text: "Erhebungsorte Runde 1: Rathaus" }],
          representative_note: "Die Befragungen sind nicht repräsentativ."
        )
      end

      it "stores nil for a report with comparison null (round 1)" do
        allow(reports_resource).to receive(:find).and_return(report.merge("comparison" => nil))

        expect(stats[:report]).to include(comparison: nil)
      end

      it "stores nil for a report without the key or with a value that is not a hash" do
        allow(reports_resource).to receive(:find).and_return(report.except("comparison"))
        expect(stats[:report]).to include(comparison: nil)

        allow(reports_resource).to receive(:find).and_return(report.merge("comparison" => ["x"]))
        expect(stats[:report]).to include(comparison: nil)
      end

      it "reads a comparison without its keys as empty values" do
        allow(reports_resource).to receive(:find).and_return(report.merge("comparison" => {}))

        expect(stats[:report][:comparison]).to eq(
          rounds: [], questions: [], not_compared: 0, hints: [], representative_note: nil
        )
      end

      it "pads a short or malformed period and skips entries that are not hashes" do
        allow(reports_resource).to receive(:find).and_return(
          report.merge("comparison" => comparison.merge("rounds" => [{ "survey_id" => 7, "period" => "x" }, "y"],
                                                      "questions" => ["z", { "rounds" => [nil, { "options" => [1] }] }]))
        )

        expect(stats[:report][:comparison][:rounds]).to eq(
          [{ survey_id: 7, period: [nil, nil] }]
        )
        expect(stats[:report][:comparison][:questions]).to eq(
          [{ rounds: [{ options: [] }] }]
        )
      end

      describe "values of a hostile type" do
        let(:hostile_values) { [[1], { "a" => 1 }] }

        def hostile_report(&block)
          hostile = Marshal.load(Marshal.dump(comparison))
          block.call(hostile)
          report.merge("comparison" => hostile)
        end

        it "stores nil, not an error, for an Array or Hash in every numeric field and counts not_compared as 0" do
          hostile_values.each do |value|
            allow(reports_resource).to receive(:find).and_return(
              hostile_report do |hostile|
                round = hostile["rounds"].first
                %w[survey_id round_number days responses_total running].each { |key| round[key] = value }
                question_round = hostile["questions"].first["rounds"].first
                %w[survey_id answered small mean].each { |key| question_round[key] = value }
                option = question_round["options"].first
                %w[count percent delta_pp].each { |key| option[key] = value }
                hostile["not_compared"] = value
              end
            )

            result = stats[:report][:comparison]

            expect(result[:not_compared]).to eq 0
            expect(result[:rounds].first.slice(:survey_id, :round_number, :days, :responses_total, :running).values)
              .to all(be_nil)
            expect(result[:questions].first[:rounds].first.slice(:survey_id, :answered, :small, :mean).values)
              .to all(be_nil)
            expect(result[:questions].first[:rounds].first[:options].first.slice(:count, :percent, :delta_pp).values)
              .to all(be_nil)
          end
        end

        it "stores nil for a Hash or Array under every text field the whitelist keeps" do
          hostile_values.each do |value|
            allow(reports_resource).to receive(:find).and_return(
              hostile_report do |hostile|
                hostile["rounds"].first["title"] = value
                question = hostile["questions"].first
                %w[prompt lineage_key question_type].each { |key| question[key] = value }
                option = question["rounds"].first["options"].first
                %w[label lineage_key].each { |key| option[key] = value }
                hostile["hints"].first.merge!("kind" => value, "text" => value)
              end
            )

            result = stats[:report][:comparison]

            expect(result[:rounds].first[:title]).to be_nil
            expect(result[:questions].first.slice(:prompt, :lineage_key, :question_type).values).to all(be_nil)
            expect(result[:questions].first[:rounds].first[:options].first.slice(:label, :lineage_key).values).to all(be_nil)
            expect(result[:hints]).to eq [{ kind: nil, text: nil }]
          end
        end

        it "keeps real numbers, booleans and strings as they are" do
          expect(stats[:report][:comparison][:rounds].first).to include(survey_id: 7, days: 14, running: false)
        end
      end
    end

    it "copies the hours per channel" do
      expect(stats[:report][:hourly]).to eq(
        time_zone: "Europe/Berlin",
        channels: [{ source: "device", location: "Rathaus", counts: [0] * 24 }]
      )
    end

    it "copies a cross tab with its table keys and reduced options" do
      table = stats[:report][:crosstabs].first

      expect(table.keys).to match_array(%i[question by question_id question_prompt multiple_choice by_label
                                           options rows highlight])
      expect(table[:options]).to eq([{ id: 111, label: "Gut" }])
      expect(table[:rows]).to eq(
        [{ key: "loc:rathaus", label: "Mitmachbox · Rathaus", n: 25, counts: [20] }]
      )
      expect(table[:highlight]).to eq(
        option_id: 111, option_label: "Gut",
        high: { key: "loc:rathaus", label: "Rathaus", count: 20, n: 25, percent: 80 },
        low: { key: "web", label: "Online", count: 1, n: 10, percent: 10 }
      )
    end

    it "keeps a table without a largest difference" do
      allow(reports_resource).to receive(:find).and_return(report.merge("crosstabs" => [crosstab.merge("highlight" => nil)]))

      expect(stats[:report][:crosstabs].first[:highlight]).to be_nil
    end

    it "takes the pinned list and its limit from the settings" do
      expect(stats[:report]).to include(pinned_crosstabs: [{ question: "q1", by: "channel" }], max_pinned: 4,
                                        crosstabs_removed: 2)
    end

    it "reduces the report questions" do
      expect(stats[:report][:questions]).to eq([{ id: 11, lineage_key: "q1", demographic: "age" }])
    end

    it "keeps the aggregated word clouds without anything else" do
      cloud = stats[:report][:open_answer_wordclouds]

      expect(cloud).to eq(
        [{ question_id: 11,
           wordcloud: { words: [{ word: "Bank", count: 5 }], text_count: 22, german_only: true, too_few: false } }]
      )
    end

    it "reads a report without its keys as empty values" do
      allow(reports_resource).to receive(:find).and_return({})

      expect(stats[:report]).to eq(
        hourly: { time_zone: nil, channels: [] }, crosstabs: [], crosstabs_removed: 0, pinned_crosstabs: [],
        max_pinned: 0, questions: [], open_answer_wordclouds: [], comparison: nil
      )
    end
  end

  describe "the whitelist" do
    it "never lets a free text or a dropped report key through" do
      json = stats.to_json

      expect(json).not_to include("Max Mustermann")
      expect(json).not_to include("Hauptstraße")
      %w[open_answers open_answer_counts themes insights runs project texts quotes internal_note
         secret sample devices extra note kiosk foo].each do |key|
        expect(json).not_to include("\"#{key}\"")
      end
    end
  end
end
