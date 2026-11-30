require "rails_helper"

describe ProjektEvaluations::SectionDataPresence do
  let(:type) { "ProjektPhase::MitmachboxPhase" }
  let(:stats) do
    {
      "linked" => true, "published" => true, "responses_total" => 12, "open_text_count" => 3,
      "results" => {
        "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 },
        "hourly" => [{ "hour" => "2026-11-10T09:00", "count" => 5 }],
        "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 9 }],
        "languages" => [{ "language" => "de", "count" => 10 }, { "language" => "en", "count" => 2 }],
        "questions" => [{ "id" => 1, "options" => [] }]
      },
      "report" => {
        "hourly" => { "channels" => [{ "source" => "web", "location" => nil, "counts" => [0, 0, 4] }] },
        "crosstabs" => [{ "question" => 1, "by" => "channel" }],
        "comparison" => { "rounds" => [{ "survey_id" => 7, "round_number" => 1 },
                                         { "survey_id" => 9, "round_number" => 2 }] }
      }
    }
  end
  let(:full) { { "phase_type" => type, "stats" => stats } }
  let(:empty) do
    {
      "phase_type" => type,
      "stats" => {
        "linked" => true, "published" => true, "responses_total" => 0, "open_text_count" => 0,
        "results" => {
          "daily" => { "counts" => [0, 0] }, "hourly" => [], "channels" => [{ "source" => "web", "count" => 0 }],
          "languages" => [{ "language" => "de", "count" => 0 }], "questions" => [{ "id" => 1 }]
        },
        "report" => { "hourly" => { "channels" => [{ "counts" => [0, 0] }] }, "crosstabs" => [] }
      }
    }
  end
  let(:unlinked) { { "phase_type" => type, "stats" => { "linked" => false, "responses_total" => 0 } } }
  let(:unpublished) do
    { "phase_type" => type, "stats" => { "linked" => true, "published" => false, "responses_total" => 0 } }
  end

  def present_keys(data)
    PdfServices::EvaluationPdfSelection.available_sections(type).select { |key| described_class.has_data?(data, key) }
  end

  it "shows every section for a phase with full data" do
    expect(present_keys(full)).to eq(%w[kpis timeline channels hours languages questions rounds crosstabs open_responses])
  end

  it "keeps only the KPIs for a linked phase with zero responses" do
    expect(present_keys(empty)).to eq(%w[kpis])
  end

  it "shows nothing for an unlinked phase" do
    expect(present_keys(unlinked)).to be_empty
  end

  it "shows the KPIs for a linked phase without a published version" do
    expect(present_keys(unpublished)).to eq(%w[kpis])
  end

  describe "the themes of the free texts" do
    let(:themed) do
      { "questions" => [{ "question_id" => 1, "themes" => [{ "title" => "Bänke", "summary" => "", "count" => 4 }] }] }
    end

    it "has data only when a stored question carries at least one theme" do
      expect(described_class.has_data?(full.merge("open_answer_themes" => themed), "open_answer_themes")).to be true
      expect(described_class.has_data?(full, "open_answer_themes")).to be false
      expect(described_class.has_data?(full.merge("open_answer_themes" => { "questions" => [] }), "open_answer_themes")).to be false
    end

    it "has no data when every question was skipped and there is no tone" do
      skipped = { "tone" => nil, "questions" => [{ "question_id" => 1, "skipped" => "too_few", "themes" => [] }] }

      expect(described_class.has_data?(full.merge("open_answer_themes" => skipped), "open_answer_themes")).to be false
    end

    it "has data when a tone is stored, also with every question skipped" do
      skipped = { "tone" => "Sachlich, kritisch",
                  "questions" => [{ "question_id" => 1, "skipped" => "too_few", "themes" => [] }] }

      expect(described_class.has_data?(full.merge("open_answer_themes" => skipped), "open_answer_themes")).to be true
      expect(described_class.has_data?(full.merge("open_answer_themes" => { "tone" => "  ", "questions" => [] }), "open_answer_themes")).to be false
    end

    it "reads symbol keys and tolerates malformed data" do
      expect(described_class.has_data?(full.merge("open_answer_themes" => themed.deep_symbolize_keys), "open_answer_themes")).to be true
      [nil, "x", [], { "questions" => "x" }, { "questions" => ["x", { "themes" => "y" }] }].each do |bad|
        expect(described_class.has_data?(full.merge("open_answer_themes" => bad), "open_answer_themes")).to be false
      end
    end
  end

  it "shows the timeline for answers only outside the platform's 14-day window" do
    stats["results"]["daily"] = { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 }
    stats["results"]["hourly"] = [{ "hour" => "2026-10-02T08:00", "count" => 4 }]

    expect(described_class.has_data?(full, "timeline")).to be true
  end

  it "hides the timeline when the hourly data has no answers or is malformed" do
    stats["results"]["hourly"] = [{ "hour" => "2026-11-10T09:00", "count" => 0 }, "x", { "hour" => "nope", "count" => 2 }]

    expect(described_class.has_data?(full, "timeline")).to be false
  end

  it "needs two languages with answers" do
    stats["results"]["languages"] = [{ "language" => "de", "count" => 10 }, { "language" => "en", "count" => 0 }]

    expect(described_class.has_data?(full, "languages")).to be(false)
  end

  it "needs answers for the questions section" do
    stats["responses_total"] = 0

    expect(described_class.has_data?(full, "questions")).to be(false)
  end

  describe "the rounds section" do
    it "needs a comparison with at least two rounds" do
      expect(described_class.has_data?(full, "rounds")).to be(true)
    end

    it "is hidden for a comparison of one round" do
      stats["report"]["comparison"] = { "rounds" => [{ "survey_id" => 9 }] }

      expect(described_class.has_data?(full, "rounds")).to be(false)
    end

    it "is hidden for comparison null (round 1), a missing comparison and anything that is not a hash" do
      [nil, "x", [], {}].each do |value|
        stats["report"]["comparison"] = value

        expect(described_class.has_data?(full, "rounds")).to be(false), value.inspect
      end

      stats["report"].delete("comparison")
      expect(described_class.has_data?(full, "rounds")).to be(false)
    end

    it "is hidden for a phase without stats" do
      expect(described_class.has_data?({ "phase_type" => type }, "rounds")).to be(false)
    end
  end

  it "is false for keys the Mitmachbox phase does not have" do
    %w[heatmap ranking tone ai_summary user_segments].each do |key|
      expect(described_class.has_data?(full, key)).to be(false), key
    end
  end

  it "tolerates a phase without stats" do
    expect(present_keys({ "phase_type" => type })).to be_empty
  end

  it "reads a hash with symbol keys like one with string keys" do
    symbolized = full.deep_symbolize_keys

    expect(present_keys(symbolized)).to eq(present_keys(full))
    expect(present_keys(symbolized)).to include("kpis", "timeline", "questions")
    expect(present_keys(empty.deep_symbolize_keys)).to eq(present_keys(empty))
  end

  it "reads the live stats of a view, string keys inside a symbol-keyed row" do
    mixed = { phase_type: type, "stats" => stats }

    expect(described_class.has_data?(mixed, "timeline")).to be(true)
    expect(described_class.has_data?(mixed, "heatmap")).to be(false)
  end

  it "leaves the other phase types unchanged" do
    voting = { "phase_type" => "ProjektPhase::VotingPhase", "stats" => {} }

    expect(described_class.has_data?(voting, "questions")).to be(true)
  end

  it "key_findings has data when findings are stored" do
    finding = { "label" => "Zustimmung", "title" => "Hohe Zustimmung", "body" => "30 von 40", "sentiment" => "positive",
                "references" => [] }

    expect(described_class.has_data?(full.merge("key_findings" => [finding]), "key_findings")).to be(true)
    expect(described_class.has_data?(full.merge(key_findings: [finding]).deep_symbolize_keys, "key_findings")).to be(true)
    expect(described_class.has_data?(full.merge("key_findings" => []), "key_findings")).to be(false)
    expect(described_class.has_data?(full, "key_findings")).to be(false)
  end

  it "ai_questions has no data" do
    expect(described_class.has_data?(full, "ai_questions")).to be(false)
  end
end
