require "rails_helper"

describe Mitmachbox::TranslationEngine do
  def stub_deepl(configured)
    allow(Deepl).to receive(:configured?).and_return(configured)
  end

  def stub_ai(available)
    allow(Ai::Settings).to receive(:ai_available?).and_return(available)
  end

  describe ".for" do
    it "uses the Consul AI for Leichte Sprache even when DeepL is configured" do
      stub_deepl(true)
      stub_ai(true)

      expect(described_class.for("ls")).to eq :ai
    end

    it "has no engine for Leichte Sprache without the AI" do
      stub_deepl(true)
      stub_ai(false)

      expect(described_class.for("ls")).to be_nil
    end

    it "uses DeepL for a language it supports" do
      stub_deepl(true)
      stub_ai(true)

      expect(described_class.for("tr")).to eq :deepl
    end

    it "uses DeepL for a language only the Mitmachbox list carries" do
      stub_deepl(true)
      stub_ai(true)

      expect(Deepl::Languages.supported?("cs")).to be false
      expect(described_class.for("cs")).to eq :deepl
    end

    it "falls back to the AI for a language DeepL does not support" do
      stub_deepl(true)
      stub_ai(true)

      expect(described_class.for("hr")).to eq :ai
    end

    it "has no engine for a language DeepL does not support when the AI is off" do
      stub_deepl(true)
      stub_ai(false)

      expect(described_class.for("hr")).to be_nil
    end

    it "falls back to the AI when DeepL is not configured" do
      stub_deepl(false)
      stub_ai(true)

      expect(described_class.for("tr")).to eq :ai
    end

    it "has no engine when neither is available" do
      stub_deepl(false)
      stub_ai(false)

      expect(described_class.for("tr")).to be_nil
    end
  end
end
