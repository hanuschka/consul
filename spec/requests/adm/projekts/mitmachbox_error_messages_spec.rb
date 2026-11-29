require "rails_helper"
require "mitmachbox/error"

describe "Adm Mitmachbox error messages", type: :request do
  let(:handler) do
    Class.new(ActionController::Base) { include Adm::Projekts::MitmachboxErrorHandling }.new
  end

  def message_for(api_code, klass = Mitmachbox::ValidationError, locale: :de, **interpolations)
    I18n.with_locale(locale) do
      handler.send(:mitmachbox_error_message, klass.new(api_code: api_code, api_message: "platform text"), **interpolations)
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
    "foreign_project" => "Die Umfrage gehört auf der Mitmachbox-Plattform zu einem fremden Projekt und kann nicht verknüpft werden.",
    "field_not_allowed" => "Dieses Feld lässt sich aus Consul nicht ändern.",
    "tafel_format" => "Die PDF hat nicht das Tafelformat (eine Seite, 420 × 594 mm, für die Folie 380 × 280 mm, jeweils mit oder ohne 3 mm Beschnitt).",
    "upload_busy" => "Gerade wird eine andere Datei geprüft. Bitte gleich noch einmal versuchen.",
    "dauertafel_missing" => "Für die Folie braucht die Organisation zuerst eine Dauertafel.",
    "print_orders_disabled" => "Bestellungen sind gerade nicht möglich.",
    "email_required" => "Für die Bestellbestätigung fehlt eine E-Mail-Adresse in Ihrem Consul-Konto.",
    "image_unavailable" => "Die Datei lässt sich gerade nicht erzeugen. Bitte später noch einmal versuchen.",
    "pdf_unavailable" => "Die Datei lässt sich gerade nicht erzeugen. Bitte später noch einmal versuchen.",
    "schedule_unsupported" => "Diese Box braucht eine neuere Firmware für Zeitpläne.",
    "wifi_unsupported" => "Diese Box braucht eine neuere Firmware für WLAN-Zugänge.",
    "assignment_inactive" => "Diese Leihe ist gerade nicht aktiv."
  }.each do |api_code, text|
    it "maps #{api_code} to its text" do
      expect(message_for(api_code)).to eq(text)
    end

    it "maps #{api_code} regardless of the HTTP status class" do
      expect(message_for(api_code, Mitmachbox::ConflictError)).to eq(text)
    end
  end

  describe "round and comparison codes" do
    let(:lock_note) do
      "Vergleichsfrage: Text und Antworten bleiben gleich, damit sich die Runden vergleichen lassen. " \
        "Zum Umformulieren die Frage löschen und neu anlegen, sie wird dann nicht mehr verglichen."
    end

    {
      "round_not_discardable" => "Diese Runde lässt sich nicht verwerfen: sie wurde schon veröffentlicht, hat Antworten oder eine spätere Runde.",
      "consul_survey" => "Diese Umfrage lässt sich nicht als Runde fortsetzen."
    }.each do |api_code, text|
      it "maps #{api_code} to its text" do
        expect(message_for(api_code, Mitmachbox::ConflictError)).to eq(text)
      end
    end

    it "maps comparison_locked to the lock note" do
      expect(message_for("comparison_locked", Mitmachbox::ConflictError)).to eq(lock_note)
    end

    it "fills the round number of round_exists from the caller" do
      expect(message_for("round_exists", Mitmachbox::ConflictError, n: 3))
        .to eq("Die Reihe geht schon bis Runde 3. Die neue Runde startet aus der letzten Runde.")
    end

    it "fills the question titles of comparison_changed from the caller" do
      expect(message_for("comparison_changed", Mitmachbox::ValidationError, questions: "„Wie zufrieden?“, „Warum?“"))
        .to eq("Diese Vergleichsfragen weichen von einer anderen Runde ab: „Wie zufrieden?“, „Warum?“. " \
               "Zum Veröffentlichen diese Fragen löschen, sie werden dann nicht mehr verglichen.")
    end

    it "falls back to the status-based text when the caller gives no number for round_exists" do
      expect(message_for("round_exists", Mitmachbox::ConflictError)).to include("platform text")
    end

    it "falls back to the status-based text when comparison_changed gets no questions" do
      expect(message_for("comparison_changed", Mitmachbox::ValidationError)).to include("platform text")
    end

    it "falls back when only some of the placeholders are filled" do
      expect(message_for("comparison_changed", Mitmachbox::ValidationError, n: 3)).to include("platform text")
    end

    it "shows a percent-brace inside a given value as is" do
      expect(message_for("round_exists", Mitmachbox::ConflictError, n: "%{x}")).to include("Runde %{x}.")
    end

    context "in a controller that includes MitmachboxPhaseScoped" do
      let(:handler) do
        Class.new(ActionController::Base) { include Adm::Projekts::MitmachboxPhaseScoped }.new
      end

      it "forwards the interpolations of round_exists" do
        expect(message_for("round_exists", Mitmachbox::ConflictError, n: 3))
          .to eq("Die Reihe geht schon bis Runde 3. Die neue Runde startet aus der letzten Runde.")
      end

      it "forwards the interpolations of comparison_changed" do
        expect(message_for("comparison_changed", Mitmachbox::ValidationError, questions: "„Warum?“"))
          .to include("„Warum?“")
      end

      it "keeps its own text for foreign_project" do
        expect(message_for("foreign_project", Mitmachbox::ForbiddenError))
          .to eq("Die Umfrage dieser Phase ist auf der Mitmachbox-Plattform keinem Projekt dieser Instanz zugeordnet.")
      end
    end

    it "forwards the interpolations through localized_mitmachbox_error_message" do
      error = Mitmachbox::ConflictError.new(api_code: "round_exists", api_message: "platform text")

      expect(I18n.with_locale(:de) { handler.send(:localized_mitmachbox_error_message, error, n: 4) })
        .to eq("Die Reihe geht schon bis Runde 4. Die neue Runde startet aus der letzten Runde.")
    end

    it "has an English text for each code" do
      expect(message_for("round_not_discardable", Mitmachbox::ConflictError, locale: :en)).to include("cannot be discarded")
      expect(message_for("consul_survey", Mitmachbox::ValidationError, locale: :en)).to include("cannot be continued")
      expect(message_for("comparison_locked", Mitmachbox::ConflictError, locale: :en)).to start_with("Comparison question")
      expect(message_for("round_exists", Mitmachbox::ConflictError, locale: :en, n: 2)).to include("round 2")
      expect(message_for("comparison_changed", Mitmachbox::ValidationError, locale: :en, questions: "Q1")).to include("Q1")
    end
  end

  it "falls back to the status-based text for unknown codes" do
    expect(message_for("something_new")).to include("platform text")
  end

  it "has an English text for every new code" do
    I18n.with_locale(:en) do
      %w[survey_not_started translations_incomplete project_archived invalid_project foreign_project
         easy_language_unreviewed version_immutable translation_running unknown_language
         schedule_unsupported wifi_unsupported assignment_inactive].each do |key|
        expect(I18n.t("adm.projekts.mitmachbox.errors.#{key}", raise: true)).to be_present
      end
    end
  end
end
