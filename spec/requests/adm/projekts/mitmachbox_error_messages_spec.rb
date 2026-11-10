require "rails_helper"

describe "Adm Mitmachbox error messages", type: :request do
  let(:handler) do
    Class.new(ActionController::Base) { include Adm::Projekts::MitmachboxErrorHandling }.new
  end

  def message_for(api_code, klass = Mitmachbox::ValidationError)
    I18n.with_locale(:de) do
      handler.send(:mitmachbox_error_message, klass.new(api_code: api_code, api_message: "platform text"))
    end
  end

  {
    "survey_not_started" => "Die Umfrage beginnt erst am Starttermin aus dem Tab „Laufzeit“. Bis dahin ist sie geplant.",
    "translations_incomplete" => "Für mindestens eine Sprache fehlen noch Übersetzungen.",
    "easy_language_unreviewed" => "Die Texte in Leichter Sprache sind noch nicht als geprüft markiert.",
    "version_immutable" => "Diese Fassung ist veröffentlicht. Sprachen lassen sich nur an einem Entwurf ändern.",
    "translation_running" => "Gerade läuft eine Übersetzung. Bitte gleich noch einmal versuchen.",
    "unknown_language" => "Diese Sprache gehört nicht (mehr) zur Umfrage.",
    "project_archived" => "Das Projekt ist auf der Mitmachbox-Plattform archiviert.",
    "invalid_project" => "Die Projektdaten wurden von der Mitmachbox-Plattform abgelehnt.",
    "foreign_project" => "Die Umfrage gehört auf der Mitmachbox-Plattform zu einem fremden Projekt und kann nicht verknüpft werden."
  }.each do |api_code, text|
    it "maps #{api_code} to its text" do
      expect(message_for(api_code)).to eq(text)
    end

    it "maps #{api_code} regardless of the HTTP status class" do
      expect(message_for(api_code, Mitmachbox::ConflictError)).to eq(text)
    end
  end

  it "falls back to the status-based text for unknown codes" do
    expect(message_for("something_new")).to include("platform text")
  end

  it "has an English text for every new code" do
    I18n.with_locale(:en) do
      %w[survey_not_started translations_incomplete project_archived invalid_project foreign_project
         easy_language_unreviewed version_immutable translation_running unknown_language].each do |key|
        expect(I18n.t("adm.projekts.mitmachbox.errors.#{key}", raise: true)).to be_present
      end
    end
  end
end
