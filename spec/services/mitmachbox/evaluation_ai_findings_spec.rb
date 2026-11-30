require "rails_helper"

# The key findings of a Mitmachbox phase: the model writes them from numbers
# only, Consul's finding shape comes out, an unbacked number is flagged.
describe Mitmachbox::EvaluationAiFindings do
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

  def finding(overrides = {})
    { "label" => "Zufriedenheit", "title" => "Der Platz gefällt", "body" => "<strong>98 von 122</strong> sagen „gut“.",
      "sentiment" => "positive", "references" => [] }.merge(overrides)
  end

  def call(stats_hash = stats)
    described_class.new(phase, stats_hash).call
  end

  it "books usage under mitmachbox.phase_key_findings" do
    expect(described_class::FEATURE).to eq("mitmachbox.phase_key_findings")
    expect(AiUsageRecord::FEATURES).to include("mitmachbox.phase_key_findings", "mitmachbox.phase_short_summary",
                                               "mitmachbox.phase_stat_question")
  end

  it "maps the model's findings to Consul's shape with empty references" do
    answers << { "findings" => [finding("references" => [{ "type" => "comment", "id" => 5 }])] }

    expect(call).to eq(
      [{ "label" => "Zufriedenheit", "title" => "Der Platz gefällt",
         "body" => "<strong>98 von 122</strong> sagen „gut“.", "sentiment" => "positive", "references" => [] }]
    )
    expect(::Ai::RubyLlmFactory).to have_received(:chat_with_json_output)
      .with(anything, feature: "mitmachbox.phase_key_findings", request_timeout: 120)
  end

  it "keeps at most four findings" do
    answers << { "findings" => Array.new(6) { |i| finding("title" => "Erkenntnis #{i}") } }

    expect(call.pluck("title")).to eq(["Erkenntnis 0", "Erkenntnis 1", "Erkenntnis 2", "Erkenntnis 3"])
  end

  it "drops a finding with a sentiment outside VALID_SENTIMENTS" do
    answers << { "findings" => [finding("title" => "Gut", "sentiment" => "great"),
                                finding("title" => "Bleibt", "sentiment" => "warning")] }

    expect(call.pluck("title")).to eq(["Bleibt"])
  end

  it "drops a finding without a body" do
    answers << { "findings" => [finding("body" => " "), finding("title" => "Bleibt")] }

    expect(call.pluck("title")).to eq(["Bleibt"])
  end

  it "marks a finding unverified when its body keeps an unbacked number" do
    answers << { "findings" => [finding, finding("title" => "Zahl erfunden", "body" => "47 Personen sind skeptisch.")] }
    answers << { "findings" => [finding, finding("title" => "Zahl erfunden", "body" => "Auch 47 sind skeptisch.")] }

    result = call

    expect(result.first).not_to have_key("unverified")
    expect(result.second).to include("title" => "Zahl erfunden", "unverified" => true)
  end

  it "marks a finding unverified when its title keeps an unbacked number" do
    answers << { "findings" => [finding("title" => "47 sind dagegen")] }
    answers << { "findings" => [finding("title" => "47 sind dagegen")] }

    expect(call.first).to include("unverified" => true)
  end

  it "marks a finding unverified when its label keeps an unbacked number" do
    answers << { "findings" => [finding("label" => "47 Gegner")] }
    answers << { "findings" => [finding("label" => "47 Gegner")] }

    expect(call.first).to include("unverified" => true)
  end

  it "takes the repaired label when the repair has only backed numbers" do
    answers << { "findings" => [finding("label" => "47 Gegner")] }
    answers << { "findings" => [finding("label" => "24 Gegner")] }

    result = call

    expect(result.first["label"]).to eq("24 Gegner")
    expect(result.first).not_to have_key("unverified")
  end

  it "takes the repaired finding when the repair has only backed numbers" do
    answers << { "findings" => [finding("body" => "47 Personen sind skeptisch.")] }
    answers << { "findings" => [finding("body" => "24 von 122 sind skeptisch.")] }

    result = call

    expect(result.first["body"]).to eq("24 von 122 sind skeptisch.")
    expect(result.first).not_to have_key("unverified")
  end

  it "returns [] without asking the model when the material is empty" do
    expect(call({ "linked" => false, "responses_total" => 0 })).to eq([])
    expect(call(nil)).to eq([])
    expect(::Ai::RubyLlmFactory).not_to have_received(:chat_with_json_output)
  end

  it "returns nil when the request fails" do
    answers << StandardError.new("Zebrastreifengeheimnis")

    expect(call).to be_nil
    expect(Rails.logger).not_to have_received(:warn).with(/Zebrastreifengeheimnis/)
  end

  it "returns nil when the model gives no usable finding" do
    answers << { "findings" => [finding("sentiment" => "great")] }

    expect(call).to be_nil
  end

  it "returns nil when the answer has no findings list" do
    answers << { "findings" => "kein Array" }

    expect(call).to be_nil
  end

  it "sends numbers only: the material, no word cloud word" do
    stats["report"] = { "open_answer_wordclouds" => [{ "question_id" => 1, "wordcloud" =>
      { "words" => [{ "word" => "Zebrastreifengeheimnis", "count" => 5 }], "text_count" => 22 } }] }
    answers << { "findings" => [finding] }

    call

    expect(asked.first).to include("98", "Wie gefällt Ihnen der Platz?")
    expect(asked.join).not_to include("Zebrastreifengeheimnis")
  end
end
