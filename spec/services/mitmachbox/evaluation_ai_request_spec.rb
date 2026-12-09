require "rails_helper"

# One checked request: ask, number check, one repair round, class-only logs.
describe Mitmachbox::EvaluationAiRequest do
  let(:projekt) { create(:projekt) }
  let(:phase) { build(:mitmachbox_phase, phase_tab_name: "Platzumfrage") }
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
      },
      "report" => {
        "open_answer_wordclouds" => [
          { "question_id" => 1,
            "wordcloud" => { "words" => [{ "word" => "Zebrastreifengeheimnis", "count" => 5 }], "text_count" => 22 } }
        ]
      } }
  end
  let(:material) { Mitmachbox::EvaluationAiMaterial.new(stats, projekt_phase: phase) }
  let(:schema) { { type: "object", properties: { findings: { type: "array" } } } }
  let(:feature) { "mitmachbox.phase_key_findings" }
  let(:request) do
    described_class.new(material: material, feature: feature, instructions: "Schreibe Erkenntnisse.",
                        projekt: projekt, schema: schema)
  end
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:answers) { [] }
  let(:asked) { [] }
  let(:instructions) { [] }

  before do
    allow(chat).to receive(:with_instructions) do |text|
      instructions << text
      chat
    end
    allow(chat).to receive(:ask) do |prompt|
      asked << prompt
      answer = answers.shift || raise("no more answers")
      raise answer if answer.is_a?(Exception)

      RubyLLM::Message.new(role: :assistant, content: answer.is_a?(String) ? answer : answer.to_json)
    end
    allow(::Ai::RubyLlmFactory).to receive(:chat_with_json_output).and_return(chat)
    allow(Rails.logger).to receive(:warn)
  end

  def answer_with(body)
    { "findings" => [{ "title" => "Der Platz gefällt", "body" => body }] }
  end

  def call
    request.call("Schreibe die Erkenntnisse.") do |answer|
      answer["findings"].each_with_index.to_h { |finding, i| ["findings.#{i}.body", finding["body"]] }
    end
  end

  it "returns the answer and no unverified paths when every number is in the material" do
    answers << answer_with("98 von 122 Personen finden den Platz gut, das sind 80 %.")

    expect(call).to eq(answer: answer_with("98 von 122 Personen finden den Platz gut, das sind 80 %."), unverified: [])
    expect(asked.size).to eq(1)
  end

  it "builds the chat with the schema, the feature and the timeout, and sends the rules with the instructions" do
    answers << answer_with("98 von 122")

    call

    expect(::Ai::RubyLlmFactory).to have_received(:chat_with_json_output)
      .with(schema, feature: feature, request_timeout: 120)
    expect(instructions.first).to start_with("Schreibe Erkenntnisse.")
    expect(instructions.first).to include(described_class::RULES)
    expect(described_class::RULES).to include("Keine Quellenmarker")
  end

  it "does not count the digits of tags or a note about the check" do
    answers << answer_with("<strong>98</strong> von 122 sagen „gut“.")

    expect(call[:unverified]).to eq([])
  end

  it "asks once more with the repair text when a number is unbacked, and takes the repaired answer" do
    answers << answer_with("47 Personen finden den Platz gut.") << answer_with("98 von 122 finden den Platz gut.")

    result = call

    expect(asked.size).to eq(2)
    expect(asked.second).to start_with("Diese Zahlen stehen nicht im Material: 47")
    expect(result).to eq(answer: answer_with("98 von 122 finden den Platz gut."), unverified: [])
  end

  it "flags the path when the repair still has the number" do
    answers << answer_with("47 Personen finden den Platz gut.") << answer_with("Nur 47 finden ihn gut.")

    result = call

    expect(asked.size).to eq(2)
    expect(result).to eq(answer: answer_with("Nur 47 finden ihn gut."), unverified: ["findings.0.body"])
  end

  it "keeps the first answer flagged when the repair raises" do
    answers << answer_with("47 Personen finden den Platz gut.") << StandardError.new("Zebrastreifengeheimnis")

    expect(call).to eq(answer: answer_with("47 Personen finden den Platz gut."), unverified: ["findings.0.body"])
    expect(Rails.logger).to have_received(:warn).with("[Mitmachbox AI] #{feature} repair failed: StandardError")
  end

  it "keeps the first answer when the repaired one is not an object" do
    answers << answer_with("47 Personen finden den Platz gut.") << "kein JSON"

    expect(call).to eq(answer: answer_with("47 Personen finden den Platz gut."), unverified: ["findings.0.body"])
  end

  it "returns nil and logs only the error class when the first ask raises" do
    answers << StandardError.new("Zebrastreifengeheimnis kam vom Anbieter")

    expect(call).to be_nil
    expect(Rails.logger).to have_received(:warn).with("[Mitmachbox AI] #{feature} failed: StandardError")
    expect(Rails.logger).not_to have_received(:warn).with(/Zebrastreifengeheimnis/)
  end

  it "returns nil when the answer is not an object" do
    answers << "Text ohne JSON"

    expect(call).to be_nil
    expect(Rails.logger).to have_received(:warn).with("[Mitmachbox AI] #{feature} failed: Mitmachbox::EvaluationAiRequest::Unusable")
  end

  it "sends the material and no wordcloud word in the prompt" do
    answers << answer_with("47 gut") << answer_with("98 von 122")
    stats["report"]["open_answer_wordclouds"].first["wordcloud"]["words"] << { "word" => "Parkplatzsorgen", "count" => 2 }

    call

    expect(asked.size).to eq(2)
    expect(asked.first).to include("Mitmachbox · Rathaus", "Wie gefällt Ihnen der Platz?")
    expect(asked.join + instructions.join).not_to include("Zebrastreifengeheimnis", "Parkplatzsorgen")
  end
end
