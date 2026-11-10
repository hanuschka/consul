require "rails_helper"

describe Mitmachbox::DraftTafelTexts do
  let(:projekt) { create(:projekt, name: "Bibliothek") }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt, start_date: Date.new(2026, 11, 20), end_date: Date.new(2026, 12, 18)) }
  let(:limits) do
    { "platform_header" => 40, "headline" => 45, "leitfragen" => 2, "leitfrage" => 90,
      "thema" => 320, "online_hinweis" => 180, "printed_url" => 60 }
  end
  let(:questions) { ["Wie oft kommen Sie her?", "Was soll sich ändern?"] }
  let(:answer) do
    { "platform_header" => "Stadt Beispiel", "headline" => "Wie soll die Bibliothek werden?",
      "thema" => "Wir planen den Umbau. Ihre Meinung zählt.",
      "leitfragen" => ["Was fehlt Ihnen?", "Was gefällt Ihnen?"],
      "online_hinweis" => "Sie können auch online mitmachen.", "printed_url" => "erfunden.example",
      "dauer_minuten" => 1, "style_direction" => "freundlich" }
  end

  before do
    set_setting("org_name", "Stadt Beispiel")
    projekt.page.update!(title: "Bibliothek neu", subtitle: "<p>Der <b>Umbau</b></p><p>beginnt</p>")
    allow(projekt).to receive(:page_content).and_return("<h2>Plan</h2><p>Wir bauen um.</p>")
    allow(phase).to receive(:projekt).and_return(projekt)
    allow(Ai::SingleTurn).to receive(:json).and_return(answer)
  end

  def draft(**options)
    described_class.call(projekt_phase: phase, limits: limits, questions: questions, **options)
  end

  def sent
    received = nil
    expect(Ai::SingleTurn).to have_received(:json) { |**arguments| received = arguments }
    received
  end

  def payload
    JSON.parse(sent[:input])
  end

  it "asks the AI once with the schema, the instructions, the feature label and a 45 second timeout" do
    draft

    expect(Ai::SingleTurn).to have_received(:json).once
    expect(sent[:feature]).to eq "mitmachbox.tafel_draft"
    expect(AiUsageRecord::FEATURES).to include("mitmachbox.tafel_draft")
    expect(sent[:timeout_seconds]).to eq 45
    expect(sent[:instructions]).to include("printed A2 participation board", 'Address readers with "Sie"')
    expect(sent[:schema][:required]).to match_array(
      %w[platform_header headline leitfragen thema online_hinweis printed_url dauer_minuten style_direction]
    )
    expect(sent[:schema][:properties][:style_direction][:enum]).to eq(
      %w[amtlich klar elegant foto hintergrundbild karte frage freundlich gespraech plakativ verspielt jugend]
    )
  end

  it "sends the project, the phase dates, the questions and the limits" do
    draft

    expect(payload).to include(
      "projekt_title" => projekt.title, "subtitle" => "Der Umbau beginnt", "organisation" => "Stadt Beispiel",
      "start_date" => "2026-11-20", "end_date" => "2026-12-18",
      "box_questions" => questions
    )
    expect(payload["page_text"]).to include("Wir bauen um.")
    expect(payload["page_text"]).not_to include("<")
    expect(payload["max_chars"]).to eq(
      "platform_header" => 40, "headline" => 45, "thema" => 320, "online_hinweis" => 180,
      "leitfragen" => 2, "leitfrage" => 90
    )
  end

  it "cuts the page text to 4000 characters" do
    allow(projekt).to receive(:page_content).and_return("<p>#{'wort ' * 2000}</p>")

    draft

    expect(payload["page_text"].length).to be <= 4000
    expect(payload["page_text"].length).to be > 3900
  end

  it "returns the drafted texts and the style" do
    result = draft

    expect(result.style_direction).to eq "freundlich"
    expect(result.content).to eq(
      "platform_header" => "Stadt Beispiel", "headline" => "Wie soll die Bibliothek werden?",
      "thema" => "Wir planen den Umbau. Ihre Meinung zählt.",
      "leitfragen" => ["Was fehlt Ihnen?", "Was gefällt Ihnen?"],
      "online_hinweis" => "Sie können auch online mitmachen.", "dauer_minuten" => 1
    )
  end

  it "never takes an address from the AI" do
    expect(draft.content).not_to have_key("printed_url")
  end

  it "cuts answers over a limit at a word boundary" do
    answer["headline"] = "Wie soll unsere neue Stadtbibliothek am Marktplatz aussehen und werden"
    answer["leitfragen"] = ["Welche Angebote wünschen Sie sich in der neuen Bibliothek am meisten, nennen Sie uns bitte alle Ihre Ideen", "Kurz?", "Dritte?"]

    result = draft

    expect(result.content["headline"]).to eq "Wie soll unsere neue Stadtbibliothek am"
    expect(result.content["headline"].length).to be <= 45
    expect(result.content["leitfragen"].size).to eq 2
    expect(result.content["leitfragen"].first.length).to be <= 90
    expect(result.content["leitfragen"].first).not_to end_with(" ")
    expect(result.content["leitfragen"].last).to eq "Kurz?"
  end

  it "drops empty leitfragen" do
    answer["leitfragen"] = ["", "  ", "Eine?"]

    expect(draft.content["leitfragen"]).to eq ["Eine?"]
  end

  it "turns an unknown style into klar" do
    answer["style_direction"] = "schnörkelig"

    expect(draft.style_direction).to eq "klar"
  end

  it "keeps the duration within 1 to 20 minutes and falls back to twenty seconds per question" do
    answer["dauer_minuten"] = 99
    expect(draft.content["dauer_minuten"]).to eq 20

    answer["dauer_minuten"] = "viel"
    expect(draft.content["dauer_minuten"]).to eq 1
  end

  it "falls back to the platform's caps when the project reports no limits" do
    answer["thema"] = "x" * 400

    result = described_class.call(projekt_phase: phase, limits: {}, questions: questions)

    expect(result.content["thema"].length).to eq 320
  end

  it "reuses the engine error list of the translation and ends as Unavailable" do
    expect(described_class::ENGINE_ERRORS).to equal(Mitmachbox::TranslateVersionTexts::ENGINE_ERRORS)

    [Faraday::TimeoutError, OpenaiApi::Error, RubyLLM::Error, Timeout::Error].each do |error|
      allow(Ai::SingleTurn).to receive(:json).and_raise(error.new("boom"))

      expect { draft }.to raise_error(described_class::Unavailable, "boom")
    end
  end

  it "does not hide programming errors" do
    allow(Ai::SingleTurn).to receive(:json).and_raise(NoMethodError)

    expect { draft }.to raise_error(NoMethodError)
  end

  it "treats an answer that is not a hash as unavailable" do
    allow(Ai::SingleTurn).to receive(:json).and_return(nil)

    expect { draft }.to raise_error(described_class::Unavailable)
  end
end
