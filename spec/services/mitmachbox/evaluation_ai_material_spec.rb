require "rails_helper"

# The AI material of a Mitmachbox phase: German facts from the stored stats,
# numbers only, copied by name.
describe Mitmachbox::EvaluationAiMaterial do
  let(:phase) do
    build(:mitmachbox_phase, phase_tab_name: "Platzumfrage", end_date: Time.zone.today + 5)
  end

  let(:question) do
    { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
      "required" => true, "answered" => 40, "reached" => 45, "open_answer_count" => 4,
      "options" => [
        { "id" => 111, "position" => 1, "label" => "Gut", "open_answer" => false, "count" => 30,
          "count_by_source" => { "device" => 20, "web" => 10 } },
        { "id" => 112, "position" => 2, "label" => "Geht so", "open_answer" => false, "count" => 10,
          "count_by_source" => { "device" => 5, "web" => 5 } }
      ] }
  end

  let(:crosstab) do
    { "question" => "q1", "by" => "channel", "question_id" => 11, "question_prompt" => "Wie gefällt Ihnen der Platz?",
      "multiple_choice" => false, "by_label" => "Erhebungsort",
      "options" => [{ "id" => 111, "label" => "Gut" }, { "id" => 112, "label" => "Geht so" }],
      "rows" => [
        { "key" => "loc:rathaus", "label" => "Mitmachbox · Rathaus", "n" => 33, "counts" => [27, 6] },
        { "key" => "loc:bibliothek", "label" => "Mitmachbox · Bibliothek", "n" => 7, "counts" => [3, 4] }
      ],
      "highlight" => { "option_id" => 111, "option_label" => "Gut",
                       "high" => { "key" => "loc:rathaus", "label" => "Rathaus", "count" => 27, "n" => 33, "percent" => 82 },
                       "low" => { "key" => "loc:bibliothek", "label" => "Bibliothek", "count" => 3, "n" => 7,
                                  "percent" => 43 } } }
  end

  let(:comparison) do
    { "rounds" => [
        { "survey_id" => 7, "round_number" => 1, "title" => "Platz Runde 1", "period" => ["2026-10-01", "2026-10-14"],
          "days" => 14, "running" => false, "responses_total" => 30 },
        { "survey_id" => 9, "round_number" => 2, "title" => "Platz Runde 2", "period" => ["2026-11-01", nil],
          "days" => nil, "running" => true, "responses_total" => 40 }
      ],
      "questions" => [
        { "lineage_key" => "q1", "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
          "rounds" => [
            { "survey_id" => 7, "answered" => 30, "small" => false, "mean" => nil,
              "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 15, "percent" => 50,
                              "delta_pp" => nil }] },
            { "survey_id" => 9, "answered" => 40, "small" => false, "mean" => nil,
              "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 30, "percent" => 75,
                              "delta_pp" => 25 }] }
          ] }
      ],
      "not_compared" => 0,
      "hints" => [{ "kind" => "places", "text" => "Erhebungsorte Runde 1: Rathaus" }],
      "representative_note" => "Die Befragungen sind nicht repräsentativ." }
  end

  let(:stats) do
    { "linked" => true, "published" => true, "survey_id" => 7, "responses_total" => 40, "responses_device" => 30,
      "responses_web" => 10, "places_count" => 2, "days_count" => 6, "languages_count" => 2, "open_text_count" => 4,
      "results" => {
        "version" => { "id" => 5, "version_number" => 2, "published_at" => "2026-11-20T08:00:00Z", "languages" => [] },
        "responses_total" => 40,
        "first_captured_at" => "2026-11-14T23:30:00Z", "last_captured_at" => "2026-11-27T13:10:00Z",
        "channels" => [
          { "source" => "web", "location" => nil, "count" => 10 },
          { "source" => "device", "location" => "Rathaus", "count" => 25 },
          { "source" => "device", "location" => nil, "count" => 5 },
          { "source" => "device", "location" => "Marktplatz", "count" => 0 }
        ],
        "languages" => [{ "language" => "de", "count" => 35 }, { "language" => "en", "count" => 5 },
                        { "language" => "fr", "count" => 0 }],
        "questions" => [question]
      },
      "report" => {
        "crosstabs" => [crosstab],
        "questions" => [{ "id" => 11, "lineage_key" => "q1", "demographic" => "age" }],
        "open_answer_wordclouds" => [],
        "comparison" => comparison
      } }
  end

  let(:material) { described_class.new(stats, projekt_phase: phase) }
  let(:facts) { material.to_h }

  def all_keys(value)
    case value
    when Hash then value.keys + value.values.flat_map { |entry| all_keys(entry) }
    when Array then value.flat_map { |entry| all_keys(entry) }
    else []
    end
  end

  describe "#to_h" do
    it "maps a full stats hash to the German facts" do
      expect(facts).to include(
        "phase" => "Platzumfrage", "stand" => "laufend", "zeitraum" => ["15.11.2026", "27.11.2026"],
        "antworten_gesamt" => 40, "antworten_mitmachbox" => 30, "antworten_online" => 10, "tage_mit_antworten" => 6,
        "erhebungsorte_anzahl" => 2, "fragen_anzahl" => 1
      )
      expect(facts["erhebungsorte"]).to eq(
        [{ "ort" => "Online", "antworten" => 10 }, { "ort" => "Mitmachbox · Rathaus", "antworten" => 25 },
         { "ort" => "Mitmachbox ohne Standort", "antworten" => 5 }]
      )
      expect(facts["sprachen"].pluck("antworten")).to eq([35, 5])
      expect(facts["fragen"]).to eq(
        [{ "frage" => "Wie gefällt Ihnen der Platz?", "typ" => "Einfachauswahl", "beantwortet_von" => 40,
           "gestellt_an" => 45, "demografisch" => true, "freitexte_anzahl" => 4,
           "antworten" => [{ "option" => "Gut", "anzahl" => 30, "prozent" => 75 },
                           { "option" => "Geht so", "anzahl" => 10, "prozent" => 25 }] }]
      )
    end

    it "maps a crosstab row with a small group and the largest difference" do
      table = facts["kreuztabellen"].first

      expect(table).to include("merkmal" => "Erhebungsort", "frage" => "Wie gefällt Ihnen der Platz?")
      expect(table["zeilen"]).to eq(
        [{ "gruppe" => "Mitmachbox · Rathaus", "n" => 33, "kleine_gruppe" => false,
           "anteile" => [{ "option" => "Gut", "prozent" => 82 }, { "option" => "Geht so", "prozent" => 18 }] },
         { "gruppe" => "Mitmachbox · Bibliothek", "n" => 7, "kleine_gruppe" => true,
           "anteile" => [{ "option" => "Gut", "prozent" => 43 }, { "option" => "Geht so", "prozent" => 57 }] }]
      )
      expect(table["groesster_unterschied"]).to include(
        "antwort" => "Gut", "unterschied_prozentpunkte" => 39,
        "hoechster_anteil" => { "gruppe" => "Rathaus", "prozent" => 82, "anzahl" => 27, "n" => 33 }
      )
    end

    it "maps the comparison of the rounds with signed changes" do
      expect(facts["vergleich"]).to eq(
        "runden" => [{ "titel" => "Platz Runde 1", "zeitraum" => ["01.10.2026", "14.10.2026"], "antworten" => 30 },
                     { "titel" => "Platz Runde 2", "zeitraum" => ["01.11.2026", nil], "antworten" => 40 }],
        "fragen" => [{ "frage" => "Wie gefällt Ihnen der Platz?", "typ" => "Einfachauswahl",
                       "runden" => [{ "runde" => "Platz Runde 1", "beantwortet_von" => 30, "kleine_gruppe" => false,
                                     "antworten" => [{ "option" => "Gut", "prozent" => 50 }] },
                                    { "runde" => "Platz Runde 2", "beantwortet_von" => 40, "kleine_gruppe" => false,
                                      "antworten" => [{ "option" => "Gut", "prozent" => 75,
                                                        "veraenderung_pp" => "+25" }] }] }],
        "hinweise" => ["Erhebungsorte Runde 1: Rathaus"],
        "repraesentativ" => "Die Befragungen sind nicht repräsentativ."
      )
    end

    it "calls a phase without an end date or past its end date running or finished" do
      phase.end_date = nil
      expect(material.to_h["stand"]).to eq("laufend")

      finished = described_class.new(stats, projekt_phase: build(:mitmachbox_phase, end_date: Time.zone.today - 1))
      expect(finished.to_h["stand"]).to eq("abgeschlossen")
    end

    it "names rating and multiple choice questions" do
      stats["results"]["questions"] = [question.merge("question_type" => "rating"),
                                       question.merge("question_type" => "multiple_choice")]

      expect(facts["fragen"].pluck("typ")).to eq(["Bewertung 1–5", "Mehrfachauswahl"])
    end

    it "is frozen" do
      expect(facts).to be_frozen
      expect(facts["fragen"].first).to be_frozen
    end

    it "keeps no wordcloud word, open answer or unknown key" do
      stats["report"]["open_answer_wordclouds"] = [
        { "question_id" => 11,
          "wordcloud" => { "words" => [{ "word" => "Zebrastreifengeheimnis", "count" => 5 }], "text_count" => 22 } }
      ]
      stats["geheim"] = "Zebrastreifengeheimnis"
      stats["results"]["questions"].first["secret"] = "Zebrastreifengeheimnis"
      stats["results"]["questions"].first["options"].first["texts"] = ["Zebrastreifengeheimnis"]
      stats["report"]["comparison"]["questions"].first["secret"] = "Zebrastreifengeheimnis"

      expect(facts.to_json).not_to include("Zebrastreifengeheimnis")
      expect(all_keys(facts) & %w[id survey_id question_id lineage_key version_number]).to be_empty
    end

    it "reads symbol keys like string keys" do
      symbolized = described_class.new(stats.deep_symbolize_keys, projekt_phase: phase)

      expect(symbolized.to_h).to eq(facts)
    end

    it "counts the Mitmachbox locations as places, like the platform, and keeps Online in the list" do
      expect(facts["erhebungsorte_anzahl"]).to eq(stats["places_count"])
      expect(facts["erhebungsorte"].pluck("ort")).to include("Online")
    end

    it "has no place count for answers from Online only" do
      stats["results"]["channels"] = [{ "source" => "web", "location" => nil, "count" => 10 }]

      expect(facts).not_to have_key("erhebungsorte_anzahl")
      expect(facts["erhebungsorte"]).to eq([{ "ort" => "Online", "antworten" => 10 }])
    end

    it "tolerates missing crosstabs, comparison and channels" do
      stats["report"].delete("crosstabs")
      stats["report"].delete("comparison")
      stats["results"].delete("channels")
      stats["results"].delete("languages")

      expect { facts }.not_to raise_error
      expect(facts.keys).not_to include("kreuztabellen", "vergleich", "erhebungsorte", "erhebungsorte_anzahl", "sprachen")
      expect(facts["antworten_gesamt"]).to eq(40)
    end

    it "tolerates stats without a report or results" do
      expect(described_class.new({ "linked" => true, "published" => true, "responses_total" => 3 },
                                 projekt_phase: phase).to_h).to include("antworten_gesamt" => 3, "fragen_anzahl" => 0)
    end
  end

  # Under five answers a demographic answer, a language or a crosstab row
  # describes single people: the AI never gets them.
  describe "with fewer than five answers" do
    let(:other_question) do
      question.merge("id" => 12, "position" => 2, "prompt" => "Was fehlt?", "answered" => 4, "reached" => 4)
    end

    before do
      stats["results"]["questions"] = [question.merge("answered" => 4, "reached" => 4), other_question]
    end

    it "leaves out the demographic questions, the languages and the crosstabs" do
      stats.merge!("responses_total" => 4, "responses_device" => 0, "responses_web" => 4)

      expect(facts["fragen"].pluck("frage")).to eq(["Was fehlt?"])
      expect(facts["fragen_anzahl"]).to eq(1)
      expect(facts.keys).not_to include("sprachen", "kreuztabellen")
      expect(facts.to_json).not_to include("Wie gefällt Ihnen der Platz?")
    end

    it "keeps them from five answers on" do
      stats.merge!("responses_total" => 5)

      expect(facts["fragen"].pluck("frage")).to eq(["Wie gefällt Ihnen der Platz?", "Was fehlt?"])
      expect(facts.keys).to include("sprachen", "kreuztabellen")
    end

    it "leaves a demographic question out of the comparison when a round has fewer than five" do
      comparison["rounds"].first["responses_total"] = 4

      expect(facts["vergleich"]["fragen"]).to eq([])
      expect(facts["vergleich"]["runden"].size).to eq(2)
    end
  end

  describe "free-text themes" do
    let(:themes) do
      { "generated_at" => "2026-11-30T10:00:00Z", "tone" => "Sehr kritisch",
        "questions" => [
          { "question_id" => 11, "prompt" => "Was fehlt am Platz?", "total" => 40, "analysed" => 37, "skipped" => nil,
            "themes" => [
              { "title" => "Mehr Sitzplätze", "summary" => "Geheimzusammenfassung Eins", "count" => 19 },
              { "title" => "Bessere Beleuchtung", "summary" => "Geheimzusammenfassung Zwei", "count" => 7, "unverified" => true }
            ] },
          { "question_id" => 12, "prompt" => "Zu wenige Texte?", "total" => 4, "analysed" => 0, "skipped" => "too_few",
            "themes" => [] }
        ] }
    end
    let(:themed) { described_class.new(stats, projekt_phase: phase, themes: themes) }

    before { allow(phase).to receive(:ai_open_answers?).and_return(true) }

    it "adds theme titles and counts when the switch is on" do
      expect(themed.to_h["freitext_themen"]).to eq(
        [{ "frage" => "Was fehlt am Platz?", "ausgewertet" => 37,
           "themen" => [{ "titel" => "Mehr Sitzplätze", "anzahl" => 19 }, { "titel" => "Bessere Beleuchtung", "anzahl" => 7 }] }]
      )
    end

    it "reads symbol keys like a fresh run delivers them" do
      fresh = { generated_at: "x", tone: "Kritisch",
                questions: [{ question_id: 11, prompt: "Was fehlt am Platz?", total: 40, analysed: 37, skipped: nil,
                              themes: [{ title: "Mehr Sitzplätze", summary: "s", count: 19 }] }] }

      expect(described_class.new(stats, projekt_phase: phase, themes: fresh).to_h["freitext_themen"])
        .to eq([{ "frage" => "Was fehlt am Platz?", "ausgewertet" => 37, "themen" => [{ "titel" => "Mehr Sitzplätze", "anzahl" => 19 }] }])
    end

    it "leaves them out when the switch is off or no themes are stored" do
      without = material.to_h

      allow(phase).to receive(:ai_open_answers?).and_return(false)
      expect(described_class.new(stats, projekt_phase: phase, themes: themes).to_h).to eq(without)

      allow(phase).to receive(:ai_open_answers?).and_return(true)
      expect(described_class.new(stats, projekt_phase: phase, themes: nil).to_h).to eq(without)
      expect(described_class.new(stats, projekt_phase: phase, themes: {}).to_h).to eq(without)
      expect(described_class.new(stats, projekt_phase: phase, themes: { "questions" => [{ "prompt" => "x", "themes" => [] }] }).to_h)
        .to eq(without)
      expect(without).not_to have_key("freitext_themen")
    end

    it "never adds a theme summary or the tone" do
      json = themed.to_h.to_json

      expect(json).not_to include("Geheimzusammenfassung", "Sehr kritisch", "summary", "tone", "generated_at")
    end

    it "lets theme counts back numbers in the number check" do
      check = Press::NumberCheck.new(themed.to_h)

      expect(check.unbacked("19 Personen nannten mehr Sitzplätze, 37 wurden ausgewertet.")).to eq([])
      expect(check.unbacked("53 Personen")).to eq(["53"])
    end
  end

  describe "#empty?" do
    it "is empty for unlinked, unpublished, zero-response and blank stats" do
      expect(described_class.new({ "linked" => false, "responses_total" => 0 }, projekt_phase: phase)).to be_empty
      expect(described_class.new(stats.merge("published" => false), projekt_phase: phase)).to be_empty
      expect(described_class.new(stats.merge("responses_total" => 0), projekt_phase: phase)).to be_empty
      expect(described_class.new({}, projekt_phase: phase)).to be_empty
      expect(described_class.new(nil, projekt_phase: phase)).to be_empty
    end

    it "has no facts when empty" do
      expect(described_class.new(stats.merge("responses_total" => 0), projekt_phase: phase).to_h).to eq({})
    end

    it "is not empty for published stats with responses" do
      expect(material).not_to be_empty
    end
  end
end
