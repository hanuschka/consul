require "rails_helper"

describe Mitmachbox::TranslateVersionTexts do
  def translation(text, state)
    { "text" => text, "by" => "edit", "state" => state }
  end

  let(:detail) do
    {
      "questions" => [
        {
          "id" => 2, "position" => 2, "prompt" => "Was wünschen Sie sich? (Mehrere Antworten möglich)",
          "question_type" => "multiple_choice", "prompt_i18n" => {},
          "options" => [
            { "id" => 21, "position" => 1, "label" => "Bänke", "label_i18n" => {} },
            { "id" => 22, "position" => 2, "label" => "Bäume",
              "label_i18n" => { "tr" => translation("Ağaçlar", "stale") } }
          ]
        },
        {
          "id" => 1, "position" => 1, "prompt" => "Wie oft kommen Sie hierher?",
          "question_type" => "single_choice",
          "prompt_i18n" => { "tr" => translation("Buraya ne sıklıkla geliyorsunuz?", "current") },
          "options" => [
            { "id" => 11, "position" => 1, "label" => "Täglich",
              "label_i18n" => { "tr" => translation("Her gün", "current") } },
            { "id" => 12, "position" => 2, "label" => "Selten",
              "label_i18n" => { "tr" => translation("Nadiren", "missing") } }
          ]
        }
      ]
    }
  end

  let(:client) { instance_double(Deepl::Client) }

  # Marks the texts with these keys as current in the language.
  def current_in(detail, lang, keys)
    detail["questions"].each do |question|
      question["prompt_i18n"] = { lang => translation("x", "current") } if keys.include?("q:#{question['id']}")
      question["options"].each do |option|
        option["label_i18n"] = { lang => translation("x", "current") } if keys.include?("o:#{option['id']}")
      end
    end
  end

  describe "with DeepL" do
    before do
      allow(Deepl).to receive(:configured?).and_return(true)
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)
      allow(Deepl::Client).to receive(:new).and_return(client)
    end

    it "sends only the missing and stale texts, in survey order, from German to the language" do
      expect(client).to receive(:translate)
        .with(["Selten", "Was wünschen Sie sich?", "Bänke", "Bäume"],
              target_locale: "tr", source_locale: "de", mitmachbox: true)
        .and_return(["Nadiren", "Ne istersiniz?", "Banklar", "Ağaçlar"])

      result = described_class.call(detail: detail, lang: "tr")

      expect(result.texts).to eq(
        "o:12" => "Nadiren", "q:2" => "Ne istersiniz?", "o:21" => "Banklar", "o:22" => "Ağaçlar"
      )
      expect(result.suggestions).to eq({})
      expect(result.errors).to eq({})
    end

    it "strips a trailing multiple-choice hint of a multiple-choice question before sending" do
      expect(client).to receive(:translate) do |texts, **|
        expect(texts).to include("Was wünschen Sie sich?")
        expect(texts.join).not_to include("Mehrere")
        texts
      end

      described_class.call(detail: detail, lang: "tr")
    end

    it "keeps a parenthesis that is not a multiple-choice hint, and the hint of a single-choice question" do
      detail["questions"][0]["prompt"] = "Was wünschen Sie sich? (zum Beispiel Bänke)"
      detail["questions"][1]["prompt_i18n"] = {}
      detail["questions"][1]["prompt"] = "Wie oft? (Mehrfach möglich)"

      expect(client).to receive(:translate) do |texts, **|
        expect(texts).to include("Was wünschen Sie sich? (zum Beispiel Bänke)", "Wie oft? (Mehrfach möglich)")
        texts
      end

      described_class.call(detail: detail, lang: "tr")
    end

    it "treats a language missing from the hash as missing" do
      detail["questions"][0]["prompt_i18n"] = nil

      expect(client).to receive(:translate) do |texts, **|
        expect(texts.size).to eq 4
        texts
      end

      described_class.call(detail: detail, lang: "tr")
    end

    it "calls nothing when every text is current" do
      detail["questions"].each do |question|
        question["prompt_i18n"] = { "tr" => translation("x", "current") }
        question["options"].each { |option| option["label_i18n"] = { "tr" => translation("x", "current") } }
      end

      expect(client).not_to receive(:translate)

      expect(described_class.call(detail: detail, lang: "tr").texts).to eq({})
    end

    it "turns a DeepL error into Unavailable and logs the original message" do
      allow(client).to receive(:translate).and_raise(Deepl::QuotaExceededError, "Quota exceeded")
      allow(Rails.logger).to receive(:error)

      expect { described_class.call(detail: detail, lang: "tr") }
        .to raise_error(Mitmachbox::TranslateVersionTexts::Unavailable)
      expect(Rails.logger).to have_received(:error).with(/Quota exceeded/)
    end
  end

  describe "with the Consul AI" do
    before do
      allow(Deepl).to receive(:configured?).and_return(false)
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    end

    def answer(*pairs)
      { "items" => pairs.map { |id, text| { "id" => id, "text" => text } } }
    end

    it "asks once per language with the platform instructions, naming the language, and a limit per item" do
      captured = nil
      allow(Ai::SingleTurn).to receive(:json) do |**args|
        captured = args
        answer(["o:12", "Rijetko"], ["q:2", "Što želite?"], ["o:21", "Klupe"], ["o:22", "Drveće"])
      end

      result = described_class.call(detail: detail, lang: "tr")

      expect(Ai::SingleTurn).to have_received(:json).once
      expect(captured[:feature]).to eq "mitmachbox.translate"
      expect(captured[:timeout_seconds]).to eq 45
      expect(captured[:schema]).to eq described_class::SCHEMA
      expect(captured[:instructions].lines.first).to include("Turkish")
      expect(captured[:instructions].squish).to include("question\") has at most 200 characters", "option\") at most 40 characters")
      expect(JSON.parse(captured[:input])).to eq(
        [
          { "id" => "o:12", "kind" => "option", "text" => "Selten", "max_chars" => 40 },
          { "id" => "q:2", "kind" => "question", "text" => "Was wünschen Sie sich? (Mehrere Antworten möglich)",
            "max_chars" => 200 },
          { "id" => "o:21", "kind" => "option", "text" => "Bänke", "max_chars" => 40 },
          { "id" => "o:22", "kind" => "option", "text" => "Bäume", "max_chars" => 40 }
        ]
      )
      expect(result.texts).to eq(
        "o:12" => "Rijetko", "q:2" => "Što želite?", "o:21" => "Klupe", "o:22" => "Drveće"
      )
    end

    it "reports a key the AI did not answer" do
      allow(Ai::SingleTurn).to receive(:json).and_return(answer(["o:12", "Rijetko"], ["q:2", "  "]))

      result = described_class.call(detail: detail, lang: "tr")

      expect(result.texts).to eq("o:12" => "Rijetko")
      expect(result.errors).to eq(
        "q:2" => "Die Übersetzung fehlt in der Antwort.",
        "o:21" => "Die Übersetzung fehlt in der Antwort.",
        "o:22" => "Die Übersetzung fehlt in der Antwort."
      )
    end

    it "uses the easy-language instructions, the box caps and the easy-language feature for ls" do
      captured = nil
      allow(Ai::SingleTurn).to receive(:json) do |**args|
        captured = args
        answer
      end
      detail["questions"][0]["prompt"] = "Was wünschen Sie sich?"
      detail["questions"][0]["options"][0]["label"] = "B" * 30
      current_in(detail, "ls", %w[q:1 o:11])

      described_class.call(detail: detail, lang: "ls")

      expect(captured[:feature]).to eq "mitmachbox.easy_language"
      expect(captured[:instructions].squish).to include("Leichte Sprache", "with at most 110 characters", "with at most 20 characters")
      input = JSON.parse(captured[:input]).index_by { |item| item["id"] }
      expect(input["q:2"]["max_chars"]).to eq 110
      expect(input["o:12"]["max_chars"]).to eq 20
      expect(input["o:21"]["max_chars"]).to eq 30
    end

    it "keeps a Leichte Sprache text over the box length as a suggestion, not as a text" do
      detail["questions"][0]["prompt"] = "Was wünschen Sie sich?"
      current_in(detail, "ls", %w[q:1 o:11])
      long = "Selten " * 5
      allow(Ai::SingleTurn).to receive(:json)
        .and_return(answer(["o:12", long.strip], ["q:2", "Was möchten Sie?"], ["o:21", "Bank"], ["o:22", "Baum"]))

      result = described_class.call(detail: detail, lang: "ls")

      expect(result.texts.keys).to contain_exactly("q:2", "o:21", "o:22")
      expect(result.suggestions).to eq("o:12" => long.strip)
      expect(result.errors).to eq("o:12" => "Zu lang für die Box, bitte kürzen.")
    end

    it "turns an AI error into Unavailable and logs the original message" do
      allow(Ai::SingleTurn).to receive(:json).and_raise(OpenaiApi::Error, "responses could not be reached")
      allow(Rails.logger).to receive(:error)

      expect { described_class.call(detail: detail, lang: "tr") }
        .to raise_error(Mitmachbox::TranslateVersionTexts::Unavailable)
      expect(Rails.logger).to have_received(:error).with(/responses could not be reached/)
    end

    [Faraday::TimeoutError.new("timeout"), Net::ReadTimeout.new, Errno::ETIMEDOUT.new].each do |timeout|
      it "turns a timeout (#{timeout.class}) into Unavailable" do
        allow(Ai::SingleTurn).to receive(:json).and_raise(timeout)
        allow(Rails.logger).to receive(:error)

        expect { described_class.call(detail: detail, lang: "tr") }
          .to raise_error(Mitmachbox::TranslateVersionTexts::Unavailable)
      end
    end

    it "treats an answer that is not a Hash as nothing answered" do
      allow(Ai::SingleTurn).to receive(:json).and_return("nope")

      result = described_class.call(detail: detail, lang: "tr")

      expect(result.texts).to eq({})
      expect(result.errors.keys).to contain_exactly("o:12", "q:2", "o:21", "o:22")
    end
  end

  it "raises Unavailable when no engine is available" do
    allow(Deepl).to receive(:configured?).and_return(false)
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)

    expect { described_class.call(detail: detail, lang: "tr") }
      .to raise_error(Mitmachbox::TranslateVersionTexts::Unavailable)
  end
end
