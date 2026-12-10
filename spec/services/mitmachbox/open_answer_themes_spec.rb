require "rails_helper"

# Themes of the free texts: one model call per question, wording scrubbed and
# checked, counts from the ids that were sent. Invented texts only.
describe Mitmachbox::OpenAnswerThemes do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt) }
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

  def texts(count)
    Array.new(count) { |i| { local: i + 1, text: "Wunsch Nummer #{i + 1} zu diesem Platz", changed: false } }
  end

  def question(overrides = {})
    { question_id: 4711, prompt: "Was fehlt?", total: 40, texts: texts(12) }.merge(overrides)
  end

  def theme(overrides = {})
    { "title" => "Mehr Sitzplätze", "summary" => "Viele wünschen sich Bänke im Schatten.", "text_ids" => [1, 2, 3] }.merge(overrides)
  end

  def call(questions = [question])
    described_class.new(phase, questions).call
  end

  it "uses its own feature key and limits" do
    expect(described_class::FEATURE).to eq("mitmachbox.open_answer_themes")
    expect([described_class::MIN_TEXTS, described_class::MAX_THEMES, described_class::TITLE_MAX,
            described_class::SUMMARY_MAX, described_class::COPY_WORDS]).to eq([10, 8, 60, 250, 6])
  end

  it "builds 3 to 8 themes per question from the model answer, the largest first" do
    answers << { "themes" => [theme,
                              theme("title" => "Mehr Licht", "summary" => "Dunkle Ecken.", "text_ids" => [4, 5]),
                              theme("title" => "Sauberkeit", "summary" => "Es geht um Müll.", "text_ids" => [6, 7, 8, 9])] }

    result = call

    expect(result.size).to eq(1)
    expect(result.first).to include("question_id" => 4711, "prompt" => "Was fehlt?", "total" => 40,
                                    "analysed" => 12, "skipped" => nil)
    expect(result.first["themes"]).to eq(
      [{ "title" => "Sauberkeit", "summary" => "Es geht um Müll.", "count" => 4 },
       { "title" => "Mehr Sitzplätze", "summary" => "Viele wünschen sich Bänke im Schatten.", "count" => 3 },
       { "title" => "Mehr Licht", "summary" => "Dunkle Ecken.", "count" => 2 }]
    )
    expect(::Ai::RubyLlmFactory).to have_received(:chat_with_json_output)
      .with(anything, feature: "mitmachbox.open_answer_themes", request_timeout: 120)
  end

  it "keeps at most 8 themes" do
    answers << { "themes" => Array.new(10) { |i| theme("title" => "Thema #{i}x", "summary" => "", "text_ids" => (1..(i + 1)).to_a) } }

    themes = call.first["themes"]

    expect(themes.size).to eq(8)
    expect(themes.pluck("count")).to eq(themes.pluck("count").sort.reverse)
    expect(themes.first["count"]).to eq(10)
  end

  it "counts only ids that were sent, each once" do
    answers << { "themes" => [theme("text_ids" => [1, 1, 2, 999, 3]), theme("title" => "Leer", "text_ids" => [998])] }

    themes = call.first["themes"]

    expect(themes.size).to eq(1)
    expect(themes.first["count"]).to eq(3)
  end

  it "never counts more than the analysed texts" do
    answers << { "themes" => [theme("text_ids" => (1..40).to_a)] }

    result = call.first

    expect(result["themes"].first["count"]).to eq(12)
    expect(result["themes"].first["count"]).to be <= result["analysed"]
  end

  it "scrubs a name the model put into a title" do
    answers << { "themes" => [theme("title" => "Wunsch von Frau Meier", "summary" => "Anrufen unter 0821 123456")] }

    result = call.first["themes"].first

    expect(result["title"]).not_to include("Meier")
    expect(result["title"]).to include("[entfernt]")
    expect(result["summary"]).not_to include("0821")
  end

  it "drops a summary that copies six words of a text and falls back to Thema 2 for a copied title" do
    sent = texts(12)
    sent[0][:text] = "Wir brauchen dringend mehr Bänke im Schatten am Rand"
    answers << { "themes" => [
      theme("title" => "Sitzplätze", "text_ids" => [2, 3, 4, 5]),
      theme("title" => "dringend mehr Bänke im Schatten am", "summary" => "Wir brauchen dringend mehr Bänke im Schatten",
            "text_ids" => [1, 6])
    ] }

    themes = call([question(texts: sent)]).first["themes"]

    expect(themes.second).to include("title" => "Thema 2", "summary" => "", "count" => 2)
    expect(themes.second).not_to have_key("unverified")
    expect(themes.first).not_to have_key("unverified")
  end

  it "does not mark a copied summary alone as unverified" do
    sent = texts(12)
    sent[0][:text] = "Wir brauchen dringend mehr Bänke im Schatten am Rand"
    answers << { "themes" => [theme("title" => "Sitzplätze", "summary" => "Wir brauchen dringend mehr Bänke im Schatten",
                                    "text_ids" => [1, 2, 3])] }

    result = call([question(texts: sent)]).first["themes"].first

    expect(result).to include("title" => "Sitzplätze", "summary" => "")
    expect(result).not_to have_key("unverified")
  end

  it "marks a theme unverified when a digit stays in the title or the summary after the checks" do
    answers << { "themes" => [theme("title" => "Zone 30", "summary" => ""), theme("title" => "Licht", "summary" => "3 Lampen", "text_ids" => [4])] }

    themes = call.first["themes"]

    expect(themes.map { |t| t["unverified"] }).to eq([true, true])
  end

  it "marks a theme with a digit as unverified" do
    answers << { "themes" => [theme("summary" => "Etwa 20 Personen wünschen sich Bänke."),
                              theme("title" => "Licht", "summary" => "", "text_ids" => [4])] }

    themes = call.first["themes"]

    expect(themes.find { |t| t["title"] == "Mehr Sitzplätze" }).to include("unverified" => true)
    expect(themes.find { |t| t["title"] == "Licht" }).not_to have_key("unverified")
  end

  it "cuts title and summary to their limits" do
    answers << { "themes" => [theme("title" => "Wort " * 30, "summary" => "Satz ohne Ende " * 40)] }

    result = call.first["themes"].first

    expect(result["title"].length).to be <= 60
    expect(result["summary"].length).to be <= 250
  end

  it "skips a question with 9 texts as too_few without a call" do
    result = call([question(texts: texts(9))])

    expect(result.first).to include("skipped" => "too_few", "themes" => [], "total" => 40)
    expect(::Ai::RubyLlmFactory).not_to have_received(:chat_with_json_output)
  end

  it "sends no platform id, source or place, only id and text under the prompt" do
    answers << { "themes" => [theme] }

    call([question(question_id: 4711, texts: texts(12))])

    prompt = asked.first
    expect(prompt).to include("Was fehlt?")
    expect(prompt).not_to include("4711")
    payload = JSON.parse(prompt[/\[.*\]/m])
    expect(payload.size).to eq(12)
    expect(payload.map(&:keys).uniq).to eq([%w[id text]])
    expect(payload.pluck("id")).to eq((1..12).to_a)
    expect(prompt).not_to match(/changed|source|location|device/)
  end

  it "returns nil and logs only the class when every call fails" do
    answers << RuntimeError.new("Max Mustermann hat 0821 123456 geschrieben")
    answers << ArgumentError.new("zweite")

    result = call([question, question(question_id: 4712, prompt: "Und sonst?")])

    expect(result).to be_nil
    expect(Rails.logger).to have_received(:warn).with(a_string_matching(/RuntimeError/))
    expect(Rails.logger).not_to have_received(:warn).with(a_string_matching(/Mustermann|0821/))
  end

  it "keeps the other questions when one call fails" do
    answers << RuntimeError.new("boom")
    answers << { "themes" => [theme] }

    result = call([question, question(question_id: 4712, prompt: "Und sonst?")])

    expect(result.pluck("question_id")).to eq([4712])
  end

  it "returns the skipped entries, not nil, when no call was needed" do
    expect(call([question(texts: texts(3))]).first["skipped"]).to eq("too_few")
  end

  it "treats an answer without usable themes as a failed call" do
    answers << { "themes" => [theme("text_ids" => [999])] }

    expect(call).to be_nil
  end
end
