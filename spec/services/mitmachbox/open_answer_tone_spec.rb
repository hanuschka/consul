require "rails_helper"

# The tone of a phase's free texts: one call over at most 200 scrubbed texts,
# each cut to 200 characters, two German words back. Invented texts only.
describe Mitmachbox::OpenAnswerTone do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt) }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:answer) { "kritisch konstruktiv" }
  let(:asked) { [] }

  before do
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:ask) do |prompt|
      asked << prompt
      RubyLLM::Message.new(role: :assistant, content: answer)
    end
    allow(::Ai::RubyLlmFactory).to receive(:chat_for).and_return(chat)
    allow(Rails.logger).to receive(:warn)
  end

  def texts(count, text: "Mehr Bänke im Schatten wären schön")
    Array.new(count) { |i| { local: i + 1, text: "#{text} #{i + 1}", changed: false } }
  end

  def questions(*counts)
    counts.each_with_index.map do |count, index|
      { question_id: 10 + index, prompt: "Frage #{index}?", total: count, texts: texts(count) }
    end
  end

  def call(list = questions(12))
    described_class.new(phase, list).call
  end

  it "uses its own feature key and limits" do
    expect(described_class::FEATURE).to eq("mitmachbox.open_answer_tone")
    expect([described_class::MAX_TEXTS, described_class::TEXT_CUT]).to eq([200, 200])
    expect(described_class::MIN_TEXTS).to eq(10)
  end

  it "returns the two words the model answers" do
    expect(call).to eq("kritisch konstruktiv")
    expect(::Ai::RubyLlmFactory).to have_received(:chat_for)
      .with(anything, feature: "mitmachbox.open_answer_tone", request_timeout: 120)
  end

  it "accepts one to three words with hyphens and trims the answer" do
    allow(chat).to receive(:ask).and_return(RubyLLM::Message.new(role: :assistant, content: " Sachlich-kritisch \n"))

    expect(call).to eq("Sachlich-kritisch")
  end

  {
    "kritisch." => "kritisch",
    "Kritisch, konstruktiv" => "Kritisch konstruktiv",
    "Kritisch, konstruktiv." => "Kritisch konstruktiv",
    "kritisch / besorgt" => "kritisch besorgt",
    "positiv; unterstützend!" => "positiv unterstützend"
  }.each do |given, expected|
    it "turns the usual model wording #{given.inspect} into #{expected.inspect}" do
      allow(chat).to receive(:ask).and_return(RubyLLM::Message.new(role: :assistant, content: given))

      expect(call).to eq(expected)
    end
  end

  context "with an unusable answer" do
    [
      "Frau Meier kritisch",
      "kritisch 2 mal",
      "sehr kritisch und doch hoffnungsvoll",
      "sehr kritisch, aber hoffnungsvoll",
      "kritisch 2.",
      "",
      ".",
      "Mail an max@web.de"
    ].each do |bad|
      it "returns nil for #{bad.inspect}" do
        allow(chat).to receive(:ask).and_return(RubyLLM::Message.new(role: :assistant, content: bad))

        expect(call).to be_nil
      end
    end

    it "returns nil for an answer longer than 40 characters" do
      allow(chat).to receive(:ask)
        .and_return(RubyLLM::Message.new(role: :assistant, content: "Unglaublichunverschämtkritischer Unverständlichkeit"))

      expect(call).to be_nil
    end
  end

  it "sends at most 200 texts, each cut to 200 characters" do
    long = Array.new(300) { |i| { local: i + 1, text: "T#{i} #{'y' * 500}", changed: false } }
    list = [{ question_id: 1, prompt: "Was fehlt?", total: 300, texts: long }]

    call(list)

    lines = asked.first.split("\n").grep(/\AT\d+ /)
    expect(lines.size).to eq(200)
    expect(lines.map(&:length).max).to eq(200)
  end

  it "takes the texts of all questions in turn when it has to cut" do
    list = [
      { question_id: 1, prompt: "A?", total: 300, texts: Array.new(300) { |i| { local: i + 1, text: "Alpha #{i}", changed: false } } },
      { question_id: 2, prompt: "B?", total: 50, texts: Array.new(50) { |i| { local: i + 1, text: "Beta #{i}", changed: false } } }
    ]

    call(list)

    expect(asked.first.scan("Beta ").size).to eq(50)
    expect(asked.first.scan("Alpha ").size).to eq(150)
  end

  it "sends the texts only, without ids or question ids" do
    call(questions(12))

    expect(asked.first).to include("Mehr Bänke im Schatten wären schön 1")
    expect(asked.first).not_to match(/question|"id"|changed|Frage/)
  end

  it "needs 10 texts in all, otherwise nil without a call" do
    expect(call(questions(4, 5))).to be_nil
    expect(::Ai::RubyLlmFactory).not_to have_received(:chat_for)
  end

  it "counts the texts of all questions together" do
    expect(call(questions(4, 6))).to eq("kritisch konstruktiv")
  end

  it "returns nil and logs only the class when the call fails" do
    allow(chat).to receive(:ask).and_raise(RuntimeError, "Max Mustermann 0821 123456")

    expect(call).to be_nil
    expect(Rails.logger).to have_received(:warn).with(a_string_matching(/RuntimeError/))
    expect(Rails.logger).not_to have_received(:warn).with(a_string_matching(/Mustermann|0821/))
  end
end
