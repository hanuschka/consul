require "rails_helper"

describe Mitmachbox::FormLanguage do
  describe ".resolve" do
    it "takes the requested language when the survey has it" do
      expect(described_class.resolve(requested: "tr", locale: :de, languages: %w[tr en])).to eq("tr")
    end

    it "always allows German" do
      expect(described_class.resolve(requested: "de", locale: :en, languages: %w[en])).to eq("de")
    end

    it "falls back to the Consul language when the survey has it" do
      expect(described_class.resolve(requested: nil, locale: :en, languages: %w[tr en])).to eq("en")
    end

    it "falls back to German when the survey lacks the Consul language" do
      expect(described_class.resolve(requested: nil, locale: :en, languages: %w[tr])).to eq("de")
    end

    it "ignores a requested language the survey does not have" do
      expect(described_class.resolve(requested: "xx", locale: :en, languages: %w[tr en])).to eq("en")
      expect(described_class.resolve(requested: "xx", locale: :de, languages: %w[tr])).to eq("de")
      expect(described_class.resolve(requested: "ru", locale: :de, languages: %w[tr])).to eq("de")
    end

    it "copes with a survey without languages and a blank request" do
      expect(described_class.resolve(requested: "", locale: :en, languages: nil)).to eq("de")
    end
  end

  describe ".lang_attribute" do
    let(:question) do
      { "prompt" => "Nutzen Sie die Bibliothek?",
        "prompt_i18n" => { "en" => { "text" => "Do you use the library?", "state" => "current" },
                           "ls" => { "text" => "Gehen Sie in die Bücherei?", "state" => "current" },
                           "tr" => { "text" => "Eski metin", "state" => "stale" } } }
    end

    it "names the language of a shown translation, German for Leichte Sprache" do
      expect(described_class.lang_attribute(question, "en")).to eq("en")
      expect(described_class.lang_attribute(question, "ls")).to eq("de")
    end

    it "names nothing for German and for a German fallback" do
      expect(described_class.lang_attribute(question, "de")).to be_nil
      expect(described_class.lang_attribute(question, "tr")).to be_nil
      expect(described_class.lang_attribute(question, "uk")).to be_nil
    end
  end

  describe ".html_lang" do
    it "is the code itself, German for Leichte Sprache" do
      expect(described_class.html_lang("tr")).to eq("tr")
      expect(described_class.html_lang("de")).to eq("de")
      expect(described_class.html_lang("ls")).to eq("de")
    end
  end

  describe ".text" do
    let(:question) do
      { "prompt" => "Nutzen Sie die Bibliothek?",
        "prompt_i18n" => { "en" => { "text" => "Do you use the library?", "by" => "edit", "state" => "current" },
                           "tr" => { "text" => "Eski metin", "by" => "edit", "state" => "stale" } } }
    end
    let(:option) do
      { "label" => "Ja", "label_i18n" => { "en" => { "text" => "Yes", "by" => "edit", "state" => "current" } } }
    end

    it "returns a current translation of a question and of an option" do
      expect(described_class.text(question, "en")).to eq("Do you use the library?")
      expect(described_class.text(option, "en")).to eq("Yes")
    end

    it "falls back to German for a stale translation" do
      expect(described_class.text(question, "tr")).to eq("Nutzen Sie die Bibliothek?")
    end

    it "falls back to German for a missing translation or missing i18n data" do
      expect(described_class.text(option, "tr")).to eq("Ja")
      expect(described_class.text({ "prompt" => "Frage" }, "en")).to eq("Frage")
      expect(described_class.text({ "label" => "Ja", "label_i18n" => nil }, "en")).to eq("Ja")
    end

    it "falls back to German for a blank current text" do
      blank = { "label" => "Ja", "label_i18n" => { "en" => { "text" => " ", "state" => "current" } } }

      expect(described_class.text(blank, "en")).to eq("Ja")
    end

    it "is always German for de" do
      german = question.merge("prompt_i18n" => { "de" => { "text" => "Anders", "state" => "current" } })

      expect(described_class.text(german, "de")).to eq("Nutzen Sie die Bibliothek?")
    end
  end

  describe ".ui_text" do
    let(:ui_texts) do
      { "tr" => { "progress" => "Soru %d / %d", "progress_open" => "Soru %d", "next" => "Sonraki soru",
                  "blank" => " " },
        "de" => { "next" => "Nächste Frage" } }
    end

    it "takes the box's text of the language, with the form's placeholders" do
      expect(described_class.ui_text(ui_texts, "tr", "next")).to eq("Sonraki soru")
      expect(described_class.ui_text(ui_texts, "tr", "progress")).to eq("Soru {current} / {total}")
      expect(described_class.ui_text(ui_texts, "tr", "progress_open")).to eq("Soru {current}")
    end

    it "leaves German, a missing language, a missing or blank text to the form's own" do
      expect(described_class.ui_text(ui_texts, "de", "next")).to be_nil
      expect(described_class.ui_text(ui_texts, "uk", "next")).to be_nil
      expect(described_class.ui_text(ui_texts, "tr", "last")).to be_nil
      expect(described_class.ui_text(ui_texts, "tr", "blank")).to be_nil
      expect(described_class.ui_text(nil, "tr", "next")).to be_nil
    end
  end
end
