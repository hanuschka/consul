require "rails_helper"

# The short summary of a Mitmachbox phase: sections written from numbers only,
# an unbacked number is flagged.
describe Mitmachbox::EvaluationAiSummary do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt, phase_tab_name: "Platzumfrage") }
  let(:stats) do
    { "linked" => true, "published" => true, "responses_total" => 122, "responses_device" => 100,
      "responses_web" => 22, "days_count" => 6,
      "results" => {
        "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 100 }],
        "questions" => [
          { "id" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
            "answered" => 122, "reached" => 122, "open_answer_count" => 3,
            "options" => [{ "label" => "Gut", "count" => 98 }, { "label" => "Schlecht", "count" => 24 }] }
        ]
      } }
  end
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:answers) { [] }
  let(:asked) { [] }

  before do
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:ask) do |prompt|
      asked << prompt
      answer = answers.shift || raise("no more answers")
      raise answer if answer.is_a?(Exception)

      RubyLLM::Message.new(role: :assistant, content: answer.to_json)
    end
    allow(::Ai::RubyLlmFactory).to receive(:chat_with_json_output).and_return(chat)
    allow(Rails.logger).to receive(:warn)
  end

  def section(overrides = {})
    { "heading" => "Beteiligung", "body" => "122 Personen haben teilgenommen, 98 von 122 finden den Platz gut." }
      .merge(overrides)
  end

  def call(stats_hash = stats)
    described_class.new(phase, stats_hash).call
  end

  it "uses its own feature key" do
    expect(described_class::FEATURE).to eq("mitmachbox.phase_short_summary")
  end

  it "maps the model's sections to Consul's shape" do
    answers << { "sections" => [section, section("heading" => "Orte"), section("heading" => "Fazit")] }

    expect(call).to eq([section, section("heading" => "Orte"), section("heading" => "Fazit")])
    expect(::Ai::RubyLlmFactory).to have_received(:chat_with_json_output)
      .with(anything, feature: "mitmachbox.phase_short_summary", request_timeout: 120)
  end

  it "keeps at most four sections" do
    answers << { "sections" => Array.new(6) { |i| section("heading" => "Abschnitt #{i}") } }

    expect(call.pluck("heading")).to eq(["Abschnitt 0", "Abschnitt 1", "Abschnitt 2", "Abschnitt 3"])
  end

  it "drops a section without a body" do
    answers << { "sections" => [section("body" => " "), section("heading" => "Bleibt")] }

    expect(call.pluck("heading")).to eq(["Bleibt"])
  end

  it "marks a section unverified when its body keeps an unbacked number" do
    answers << { "sections" => [section, section("heading" => "Erfunden", "body" => "47 Personen sind skeptisch.")] }
    answers << { "sections" => [section, section("heading" => "Erfunden", "body" => "Auch 47 sind skeptisch.")] }

    result = call

    expect(result.first).not_to have_key("unverified")
    expect(result.second).to include("heading" => "Erfunden", "unverified" => true)
  end

  it "marks a section unverified when its heading keeps an unbacked number" do
    answers << { "sections" => [section("heading" => "47 Stimmen")] }
    answers << { "sections" => [section("heading" => "47 Stimmen")] }

    expect(call.first).to include("unverified" => true)
  end

  it "returns [] without asking the model when the material is empty" do
    expect(call({ "linked" => true, "published" => false, "responses_total" => 5 })).to eq([])
    expect(::Ai::RubyLlmFactory).not_to have_received(:chat_with_json_output)
  end

  it "returns nil when the request fails" do
    answers << StandardError.new("Zebrastreifengeheimnis")

    expect(call).to be_nil
    expect(Rails.logger).not_to have_received(:warn).with(/Zebrastreifengeheimnis/)
  end

  it "returns nil when the model gives no usable section" do
    answers << { "sections" => [section("body" => "")] }

    expect(call).to be_nil
  end

  describe "with themes of the free texts" do
    let(:themes) do
      { "tone" => "Sehr kritisch",
        "questions" => [{ "question_id" => 1, "prompt" => "Was fehlt am Platz?", "total" => 40, "analysed" => 31,
                          "themes" => [{ "title" => "Mehr Sitzplätze", "summary" => "Geheimzusammenfassung", "count" => 19 }] }] }
    end

    before do
      allow(::Ai::Settings).to receive(:ai_available?).and_return(true)
      phase.settings.find_by(key: "feature.mitmachbox.ai_open_answers").update!(value: "active")
    end

    it "sends titles and counts, accepts a theme count, sends no summary or tone" do
      answers << { "sections" => [{ "heading" => "Themen", "body" => "19 nennen mehr Sitzplätze." }] }

      result = described_class.new(ProjektPhase.find(phase.id), stats, themes: themes).call

      expect(result.first).not_to have_key("unverified")
      expect(asked.first).to include("Mehr Sitzplätze")
      expect(asked.join).not_to include("Geheimzusammenfassung", "Sehr kritisch")
    end
  end


  it "returns nil when the answer has no sections list" do
    answers << { "sections" => nil }

    expect(call).to be_nil
  end
end
