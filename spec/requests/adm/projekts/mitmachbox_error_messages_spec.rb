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

  file_unavailable = "Die Datei lässt sich derzeit nicht erzeugen. Bitte versuchen Sie es später erneut."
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
    "email_required" => "In Ihrem Consul-Konto fehlt eine E-Mail-Adresse, " \
                         "an die die Mitmachbox-Plattform schreiben kann.",
    "image_unavailable" => file_unavailable,
    "pdf_unavailable" => file_unavailable,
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
        moved = "Die Umfrage dieser Phase liegt auf der Mitmachbox-Plattform " \
                "inzwischen in einem anderen Projekt. " \
                "Boxen, Ergebnisse und Freitexte lassen sich deshalb hier in Consul nicht mehr bearbeiten."

        expect(message_for("foreign_project", Mitmachbox::ForbiddenError)).to eq(moved)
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

  describe "result board codes" do
    def error_with(api_code, details = nil, klass: Mitmachbox::ValidationError)
      klass.new(api_code: api_code, api_message: "platform text", details: details)
    end

    def text_for(error, locale: :de)
      I18n.with_locale(locale) { handler.send(:mitmachbox_error_message, error) }
    end

    {
      "insights_not_approved" => "Es sind noch keine Kernaussagen freigegeben.",
      "tafel_text_overflow" => "Ein Text ist für die Tafel zu lang. Bitte kürzen Sie ihn.",
      "not_a_foil_project" => "Eine Ergebnis-Folie gibt es nur für Projekte mit Dauertafel.",
      "social_graphic_unavailable" => "Das Bild lässt sich derzeit nicht erzeugen. Bitte versuchen Sie es später erneut.",
      "graphic_unavailable" => "Das Bild lässt sich derzeit nicht erzeugen. Bitte versuchen Sie es später erneut."
    }.each do |api_code, text|
      it "maps #{api_code} to its text" do
        expect(message_for(api_code)).to eq(text)
      end
    end

    %w[invalid_result_tafel result_tafel_incomplete].each do |api_code|
      it "joins the platform messages of #{api_code} with a semicolon" do
        error = error_with(api_code, { "errors" => ["Kopfzeile fehlt", "Überschrift zu lang"] })

        expect(text_for(error)).to eq("Die Ergebnis-Tafel ist noch nicht vollständig: Kopfzeile fehlt; Überschrift zu lang")
      end

      it "tolerates hashes and strings in the errors of #{api_code}" do
        error = error_with(api_code, { "errors" => [{ "message" => "Kopfzeile fehlt" }, "Dank fehlt", { "field" => "x" }, "", nil] })

        expect(text_for(error)).to eq(
          "Die Ergebnis-Tafel ist noch nicht vollständig: Kopfzeile fehlt; Dank fehlt; #{{ "field" => "x" }}"
        )
      end

      it "gives the text without the colon when #{api_code} has no details" do
        [nil, {}, { "errors" => [] }, "oops", ["x"]].each do |details|
          expect(text_for(error_with(api_code, details))).to eq("Die Ergebnis-Tafel ist noch nicht vollständig.")
        end
      end
    end

    %w[result_tafel_mentions_location social_graphic_mentions_location].each do |api_code|
      it "quotes the passages of #{api_code}" do
        error = error_with(api_code, { "passages" => ["Rathausplatz", "Park Nord"] })

        expect(text_for(error)).to eq(
          "Der Text nennt einen Standort der Box und würde so Rückschlüsse auf einzelne Orte zulassen: " \
          "„Rathausplatz“, „Park Nord“. Bitte formulieren Sie die Stelle allgemeiner."
        )
      end

      it "gives the text without the colon when #{api_code} has no passages" do
        [nil, {}, { "passages" => [] }].each do |details|
          expect(text_for(error_with(api_code, details))).to eq(
            "Der Text nennt einen Standort der Box und würde so Rückschlüsse auf einzelne Orte zulassen. " \
            "Bitte formulieren Sie die Stelle allgemeiner."
          )
        end
      end
    end

    it "lets an explicit interpolation of the caller win over the details" do
      error = error_with("invalid_result_tafel", { "errors" => ["aus der Plattform"] })

      expect(I18n.with_locale(:de) { handler.send(:mitmachbox_error_message, error, errors: "vom Aufrufer") })
        .to eq("Die Ergebnis-Tafel ist noch nicht vollständig: vom Aufrufer")
    end

    it "does not interpolate a percent-brace inside a platform message" do
      error = error_with("invalid_result_tafel", { "errors" => ["zu lang %{x}"] })

      expect(text_for(error)).to eq("Die Ergebnis-Tafel ist noch nicht vollständig: zu lang %{x}")
    end

    it "has an English text for each code, with and without details" do
      expect(text_for(error_with("insights_not_approved"), locale: :en)).to be_present
      expect(text_for(error_with("not_a_foil_project"), locale: :en)).to be_present
      expect(text_for(error_with("tafel_text_overflow"), locale: :en)).to be_present
      expect(text_for(error_with("graphic_unavailable"), locale: :en)).to be_present
      expect(text_for(error_with("invalid_result_tafel", { "errors" => ["A", "B"] }), locale: :en)).to include("A; B")
      expect(text_for(error_with("invalid_result_tafel"), locale: :en)).to be_present
      expect(text_for(error_with("result_tafel_mentions_location", { "passages" => ["X"] }), locale: :en)).to include("„X“")
      expect(text_for(error_with("result_tafel_mentions_location"), locale: :en)).to be_present
    end
  end

  describe "instance page codes" do
    def error_with(api_code, details = nil, klass: Mitmachbox::ValidationError)
      klass.new(api_code: api_code, api_message: "platform text", details: details)
    end

    def text_for(error, locale: :de)
      I18n.with_locale(locale) { handler.send(:mitmachbox_error_message, error) }
    end

    {
      "return_label_too_early" => "Ein Rücksendeschein lässt sich erst kurz vor Ende der Leihe erstellen.",
      "loan_ended" => "Die Leihe ist schon beendet.",
      "loan_unbounded" => "Diese Leihe hat kein Enddatum.",
      "dhl_rejected" => "DHL hat den Rücksendeschein abgelehnt. Bitte die Adresse prüfen.",
      "dhl_unavailable" => "DHL ist gerade nicht erreichbar. Bitte später noch einmal versuchen.",
      "no_return_label" => "Für diese Box gibt es noch keinen Rücksendeschein.",
      "shipper_invalid" => "Die Absenderadresse ist unvollständig. Bitte prüfen Sie Vor- und Nachname, Straße, Hausnummer, PLZ und Ort.",
      "invalid_source" => "Diese Art der Dauertafel gibt es nicht.",
      "no_upload" => "Bitte zuerst eine PDF hochladen.",
      "template_without_plate" => "Diese Vorlage braucht eine Platte.",
      "too_many_files" => "Es sind keine weiteren Bilder möglich. Bitte zuerst ein Bild entfernen.",
      "invalid_brand_colors" => "Bitte gültige Farben angeben (#RRGGBB)."
    }.each do |api_code, text|
      it "maps #{api_code} to its text" do
        expect(message_for(api_code)).to eq(text)
      end

      it "has an English text for #{api_code}" do
        expect(message_for(api_code, locale: :en)).to be_present
        expect(message_for(api_code, locale: :en)).not_to include("platform text")
      end
    end

    it "keeps the existing texts of codes the instance page shares with the phase tabs" do
      expect(message_for("email_required"))
        .to eq("In Ihrem Consul-Konto fehlt eine E-Mail-Adresse, an die die Mitmachbox-Plattform " \
               "schreiben kann.")
      expect(message_for("tafel_text_overflow")).to eq("Ein Text ist für die Tafel zu lang. Bitte kürzen Sie ihn.")
      expect(message_for("pdf_unavailable")).to eq(message_for("image_unavailable"))
      expect(message_for("upload_busy")).to start_with("Gerade wird")
    end

    it "lists the platform errors of dauertafel_invalid" do
      error = error_with("dauertafel_invalid", { "errors" => ["Kopfzeile fehlt", { "message" => "Claim zu lang" }] })

      expect(text_for(error)).to eq("Die Dauertafel ist so nicht vollständig: Kopfzeile fehlt; Claim zu lang")
    end

    it "gives dauertafel_invalid without the colon when the details carry no errors" do
      [nil, {}, { "errors" => [] }].each do |details|
        expect(text_for(error_with("dauertafel_invalid", details))).to eq("Die Dauertafel ist so nicht vollständig.")
      end
    end

    it "has an English text for dauertafel_invalid with and without details" do
      expect(text_for(error_with("dauertafel_invalid", { "errors" => ["A", "B"] }), locale: :en)).to include("A; B")
      expect(text_for(error_with("dauertafel_invalid"), locale: :en)).to be_present
      expect(text_for(error_with("dauertafel_invalid"), locale: :en)).not_to include("platform text")
    end
  end

  it "falls back to the status-based text for unknown codes" do
    expect(message_for("something_new")).to include("platform text")
  end

  describe "the platform's own message in the status-based text" do
    def raw_message_for(text, klass = Mitmachbox::ValidationError, locale: :de)
      I18n.with_locale(locale) do
        handler.send(:mitmachbox_error_message, klass.new(api_code: "unprocessable_entity", api_message: text))
      end
    end

    it "keeps a German message" do
      expect(raw_message_for("Die Beteiligung ist beendet."))
        .to eq "Die Eingaben wurden von der Mitmachbox-Plattform nicht akzeptiert: Die Beteiligung ist beendet."
      expect(raw_message_for("Es gibt nichts zu veröffentlichen.", Mitmachbox::ConflictError))
        .to eq "Die Aktion ist derzeit nicht möglich: Es gibt nichts zu veröffentlichen."
    end

    it "leaves out an English message in the German text" do
      ["Title can't be blank", "Open answer is already set on another option of this question",
       "Device is retired"].each do |text|
        expect(raw_message_for(text)).to eq "Die Eingaben wurden von der Mitmachbox-Plattform nicht akzeptiert."
      end
      expect(raw_message_for("Record already exists", Mitmachbox::ConflictError))
        .to eq "Die Aktion ist derzeit nicht möglich."
    end

    it "keeps an English message in the English text and leaves out a German one" do
      expect(raw_message_for("Title can't be blank", locale: :en))
        .to eq "The input was not accepted by the Mitmachbox platform: Title can't be blank"
      expect(raw_message_for("Die Beteiligung ist beendet.", locale: :en))
        .to eq "The input was not accepted by the Mitmachbox platform."
    end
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
