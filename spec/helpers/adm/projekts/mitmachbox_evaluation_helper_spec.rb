require "rails_helper"

# The display helpers of the Mitmachbox section of the project evaluation, on
# the shape the stored stats have (string keys, nothing the platform did not
# send).
describe Adm::Projekts::MitmachboxEvaluationHelper do
  around { |example| I18n.with_locale(:de, &example) }

  describe "#mitmachbox_evaluation_daily" do
    let(:results) { { "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 11 + [3, 2, 35] } } }

    it "gives a label and a value for each of the 14 days" do
      daily = helper.mitmachbox_evaluation_daily(results)

      expect(daily[:labels].size).to eq 14
      expect(daily[:labels].first).to include("14.11.")
      expect(daily[:labels].last).to include("27.11.")
      expect(daily[:values]).to eq([0] * 11 + [3, 2, 35])
    end

    it "is empty without a daily window" do
      expect(helper.mitmachbox_evaluation_daily({})).to eq(labels: [], values: [])
      expect(helper.mitmachbox_evaluation_daily(nil)).to eq(labels: [], values: [])
    end

    it "is empty when the window has counts but no start date" do
      expect(helper.mitmachbox_evaluation_daily("daily" => { "counts" => [1, 2] })).to eq(labels: [], values: [])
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
end
