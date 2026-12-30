require "rails_helper"

describe Mitmachbox::Resources::Translations do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:translations) { described_class.new(client) }

  before do
    allow(client).to receive(:patch).and_return({ "ok" => true })
    allow(client).to receive(:put).and_return({ "stored" => [], "errors" => {}, "version" => {} })
  end

  describe "#update" do
    it "patches the text of a question translation" do
      translations.update(3, 5, question_id: 12, lang: "tr", text: "Merhaba")

      expect(client).to have_received(:patch)
        .with("/surveys/3/versions/5/questions/12/translations/tr", body: { text: "Merhaba" })
    end

    it "patches the text of an option translation" do
      translations.update(3, 5, question_id: 12, option_id: 40, lang: "uk", text: "Так")

      expect(client).to have_received(:patch)
        .with("/surveys/3/versions/5/questions/12/options/40/translations/uk", body: { text: "Так" })
    end

    it "confirms a translation instead of sending a text" do
      translations.update(3, 5, question_id: 12, lang: "tr", confirm: true)

      expect(client).to have_received(:patch)
        .with("/surveys/3/versions/5/questions/12/translations/tr", body: { confirm: true })
    end

    it "returns the platform answer" do
      expect(translations.update(3, 5, question_id: 12, lang: "tr", text: "x")).to eq({ "ok" => true })
    end

    it "percent-encodes the ids" do
      translations.update("a/b", 5, question_id: 12, lang: "tr", text: "x")

      expect(client).to have_received(:patch)
        .with("/surveys/a%2Fb/versions/5/questions/12/translations/tr", body: { text: "x" })
    end

    ["../x", "TR", "t", "tur", "", nil, "t/", "tr\n"].each do |lang|
      it "refuses the language #{lang.inspect}" do
        expect { translations.update(3, 5, question_id: 12, lang: lang, text: "x") }.to raise_error(ArgumentError)
        expect(client).not_to have_received(:patch)
      end
    end
  end

  describe "#bulk_update" do
    it "puts all texts of one language" do
      texts = { "q:12" => "Merhaba", "o:40" => "Evet" }

      result = translations.bulk_update(3, 5, "tr", texts)

      expect(client).to have_received(:put)
        .with("/surveys/3/versions/5/translations/tr", body: { texts: texts })
      expect(result).to eq({ "stored" => [], "errors" => {}, "version" => {} })
    end

    it "sends more than 200 texts in calls of at most 200 and merges the answers" do
      texts = (1..450).to_h { |i| ["q:#{i}", "Text #{i}"] }
      calls = []
      allow(client).to receive(:put) do |_path, body:|
        calls << body[:texts]
        first = body[:texts].keys.first
        { "stored" => body[:texts].keys - [first], "errors" => { first => { "message" => "too long" } },
          "version" => { "call" => calls.size } }
      end

      result = translations.bulk_update(3, 5, "tr", texts)

      expect(calls.map(&:size)).to eq([200, 200, 50])
      expect(calls.reduce(:merge)).to eq(texts)
      expect(result["stored"].size).to eq(447)
      expect(result["errors"].keys).to eq(["q:1", "q:201", "q:401"])
      expect(result["version"]).to eq({ "call" => 3 })
    end

    it "refuses an invalid language" do
      expect { translations.bulk_update(3, 5, "../x", {}) }.to raise_error(ArgumentError)
      expect(client).not_to have_received(:put)
    end
  end
end
