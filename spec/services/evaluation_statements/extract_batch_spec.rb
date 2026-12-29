require "rails_helper"

# Invented contributions only.
describe EvaluationStatements::ExtractBatch do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:asked) { [] }
  let(:answer) { { "contributions" => [] } }

  before do
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:ask) do |prompt|
      asked << prompt
      raise answer if answer.is_a?(Exception)

      RubyLLM::Message.new(role: :assistant, content: answer.is_a?(String) ? answer : answer.to_json)
    end
    allow(chat).to receive(:with_schema).and_return(chat)
    allow(::Ai::RubyLlmFactory).to receive(:chat_for).and_return(chat)
    allow(Rails.logger).to receive(:warn)
  end

  def source(description, title: "Spielplatz")
    proposal = create(:proposal, projekt_phase: phase, title: title, description: description)
    phase.evaluation_sources.create!(source: proposal)
  end

  def statement(from, to, kind = "problem", label = "Bänke kaputt")
    { "from" => from, "to" => to, "kind" => kind, "label" => label }
  end

  def passages(source)
    text = EvaluationStatements::ContributionText.new(source.source).text
    source.reload.evaluation_statements.order(:id).map do
 [text[it.start_pos...it.end_pos], it.kind, it.label] end
  end

  describe "the example of the concept" do
    let(:answer) do
      { "contributions" => [{ "number" => 1, "statements" => [
        statement(1, 1, "solution", "Mehr Schatten"),
        statement(2, 2, "problem", "Bänke kaputt"),
        statement(2, 2, "problem", "Beleuchtung fehlt")
      ] }] }
    end

    it "stores three statements at the right passages" do
      example = source("<p>Der Spielplatz 🛝 braucht mehr Schatten.</p>" \
                       "<p>Die Bänke sind kaputt, und nachts ist es zu dunkel.</p>")

      expect(EvaluationStatements::ExtractBatch.call(phase, [example])).to be(true)
      expect(passages(example)).to eq(
        [["Der Spielplatz 🛝 braucht mehr Schatten.", "solution", "Mehr Schatten"],
         ["Die Bänke sind kaputt, und nachts ist es zu dunkel.", "problem", "Bänke kaputt"],
         ["Die Bänke sind kaputt, und nachts ist es zu dunkel.", "problem", "Beleuchtung fehlt"]]
      )
      expect(example).to be_done
      expect(example.text_digest).to eq(EvaluationStatements::ContributionText.new(example.source).digest)
      expect(::Ai::RubyLlmFactory).to have_received(:chat_for)
        .with(anything, feature: "evaluation_statements.extract", request_timeout: 120)
      expect(chat).to have_received(:with_schema).with(described_class::SCHEMA)
    end
  end

  describe "the model" do
    def model_asked
      profile = nil
      allow(::Ai::RubyLlmFactory).to receive(:chat_for) do |given, **|
        profile = given
        chat
      end
      EvaluationStatements::ExtractBatch.call(phase, [source("Zu laut.")])
      profile.model
    end

    it "is the light tier on OpenAI, whatever the default model is" do
      Setting["ai.llm_model"] = "gpt-6-astra"

      expect(model_asked).to eq(::Ai::Settings::LIGHT_MODEL)
    end

    it "is the configured one on an instance with its own endpoint" do
      Setting["ai.llm_api_endpoint"] = "https://llm.example.org/v1"
      Setting["ai.llm_custom_model"] = "own-model"

      expect(model_asked).to eq("own-model")
    end
  end

  it "is a known AI feature" do
    expect(AiUsageRecord::FEATURES).to include(described_class::FEATURE)
  end

  it "sends numbered sentences without database ids or the author" do
    first = source("Mehr Licht. Und Bänke.", title: "Park")
    second = source("Zu laut.")
    EvaluationStatements::ExtractBatch.call(phase, [first, second])

    expect(JSON.parse(asked.sole.lines.last)).to eq(
      [{ "nummer" => 1, "titel" => "Park", "saetze" => { "1" => "Mehr Licht.", "2" => "Und Bänke." }},
       { "nummer" => 2, "titel" => "Spielplatz", "saetze" => { "1" => "Zu laut." }}]
    )
    expect(asked.sole).not_to include(first.source.author.name)
  end

  context "with an answer that is partly invented" do
    let(:answer) do
      { "contributions" => [
        { "number" => 1, "statements" => [
          statement(1, 1), statement(0, 1), statement(1, 3), statement(2, 1), statement("1", "1"),
          statement(1, 1),
          statement(2, 2, "praise"), statement(2, 2, "concern", " "), "Unsinn"
        ] },
        { "number" => 9, "statements" => [statement(1, 1)] }
      ] }
    end

    it "keeps only what points into the contribution, once" do
      example = source("Die Bänke sind kaputt. Es ist laut.")

      EvaluationStatements::ExtractBatch.call(phase, [example])

      expect(passages(example)).to eq([["Die Bänke sind kaputt.", "problem", "Bänke kaputt"]])
      expect(EvaluationStatement.count).to eq(1)
    end
  end

  context "when a contribution is missing or answered with nothing usable" do
    let(:answer) do
      {
        "contributions" => [
          { "number" => 1, "statements" => [] },
          { "number" => 3, "statements" => [statement(7, 8)] }
        ]
      }
    end

    it "tells no statement, no answer and a useless answer apart" do
      sources = [source("Danke!"), source("Zu laut."), source("Zu dunkel.")]

      expect(EvaluationStatements::ExtractBatch.call(phase, sources)).to be(true)
      expect(sources.map { it.reload.status }).to eq(%w[done failed failed])
    end
  end

  context "with personal data and a long wording in the label" do
    let(:answer) do
      { "contributions" => [{ "number" => 1, "statements" => [
        statement(1, 1, "problem", "Frau Musterfrau ist unter 0821 1234567 erreichbar"),
        statement(1, 1, "problem", "sehr langes Wort " * 10)
      ] }] }
    end

    it "removes the data and shortens the label" do
      example = source("Bitte rufen Sie an.")
      EvaluationStatements::ExtractBatch.call(phase, [example])
      labels = passages(example).map(&:last)

      expect(labels.first).not_to match(/Musterfrau|0821/)
      expect(labels.last.length).to be <= 80
      expect(labels.last).to end_with("…")
    end
  end

  [RuntimeError.new("Mehr Licht am See"), "kein JSON", { "contributions" => "x" }].each do |bad|
    context "when the call ends with #{bad.class}" do
      let(:answer) { bad }

      it "fails its own contributions, keeps old statements and logs no text" do
        example = source("Mehr Licht am See.")
        example.evaluation_statements.create!(start_pos: 0, end_pos: 4, label: "Alt", kind: :problem)
        other = source("Zu laut.")

        expect(EvaluationStatements::ExtractBatch.call(phase, [example])).to be(false)
        expect(example.reload).to be_failed
        expect(example.evaluation_statements.count).to eq(1)
        expect(other.reload).to be_pending
        expect(Rails.logger).to have_received(:warn).with(/evaluation_statements.extract failed: [\w:]+\z/)
      end
    end
  end

  context "when the contribution changes while the model answers" do
    let(:answer) { { "contributions" => [{ "number" => 1, "statements" => [statement(1, 1)] }] } }

    def during_the_call(&block)
      allow(chat).to receive(:ask) do
        block.call
        RubyLLM::Message.new(role: :assistant, content: answer.to_json)
      end
    end

    it "remembers which text was read, so an edited one counts as changed" do
      example = source("Mehr Licht.")
      during_the_call { Proposal.find(example.source_id).update!(description: "Weniger Licht.") }

      EvaluationStatements::ExtractBatch.call(phase, [example])

      current = EvaluationStatements::ContributionText.new(Proposal.find(example.source_id))
      expect(example.reload.text_digest).not_to eq(current.digest)
    end

    it "copes with a hidden and with a deleted one" do
      hidden = source("Mehr Licht.")
      during_the_call { Proposal.find(hidden.source_id).hide }
      expect(EvaluationStatements::ExtractBatch.call(phase, [hidden])).to be(true)

      deleted = source("Mehr Licht.")
      during_the_call { Proposal.find(deleted.source_id).destroy! }
      expect(EvaluationStatements::ExtractBatch.call(phase, [deleted])).to be(true)
      expect(EvaluationSource.exists?(deleted.id)).to be(false)
    end
  end
end
