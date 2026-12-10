require "rails_helper"

# The settings tab: online and box participation, AI analysis of free texts,
# duplicate protection, the Consul confirmation basis and access codes.
describe "Adm Mitmachbox settings tab", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey_id) { projekt_phase.mitmachbox_survey_id }
  let(:protection) { "open" }
  let(:locked) { false }
  let(:project) do
    { "id" => 3, "duplicate_protection" => protection, "count_unconfirmed" => false,
      "duplicate_protection_locked" => locked }
  end
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "box_participation" => false, "current_version_id" => nil, "project" => project }
  end
  let(:codes_summary) do
    { "max" => 2000, "total" => 150, "used" => 12, "used_device" => 5, "used_web" => 7,
      "batches" => [
        { "batch" => 1, "count" => 100, "used" => 12, "created_at" => "2026-11-01T10:00:00Z" },
        { "batch" => 2, "count" => 50, "used" => 0, "created_at" => "2026-11-02T10:00:00Z" }
      ] }
  end

  let(:surveys) do
    instance_double(Mitmachbox::Resources::Surveys, find: survey, update: survey, update_protection: survey)
  end
  let(:access_codes) do
    instance_double(Mitmachbox::Resources::AccessCodes,
                    list: codes_summary, create: codes_summary, destroy: nil, pdf: "%PDF-1.4 fake")
  end
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, access_codes: access_codes)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def tab
    get mitmachbox_settings_adm_projekts_phase_path(projekt_phase)
    Capybara.string(response.body)
  end

  def platform_error(code, klass: Mitmachbox::ValidationError)
    klass.new(api_code: code, api_message: "platform text", http_status: 422)
  end

  def confirmation_value
    projekt_phase.reload.settings.find_by!(key: "feature.mitmachbox.confirmation_level").value
  end

  describe "phase tab" do
    it "explains the tab in a hint" do
      expect(tab).to have_css(".adm-hint__text",
                              text: I18n.t("adm.projekts.phases.mitmachbox_settings.hint_text", locale: :de))
    end

    it "is the second tab, labelled Einstellungen" do
      expect(projekt_phase.admin_nav_bar_items.first(2)).to eq %w[mitmachbox_overview mitmachbox_settings]
      expect(I18n.t("adm.projekts.phases.projekt_phase.mitmachbox_settings", locale: :de)).to eq "Einstellungen"
      expect(I18n.t("adm.projekts.phases.projekt_phase.mitmachbox_settings", locale: :en)).to eq "Settings"
      expect(tab).to have_css("a[href='#{mitmachbox_settings_adm_projekts_phase_path(projekt_phase)}']", text: "Einstellungen")
    end

    it "renders the moved rows in order: online, box participation, AI, protection" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      html = tab.native.to_html
      online = html.index(I18n.t("projekt_phase_setting.mitmachbox_phase.feature.general.answer_survey_online", locale: :de))
      box = html.index("Teilnahmezahlen auf der Box zeigen")
      ai = html.index("Freitexte mit KI auswerten")
      protection = html.index(mitmachbox_protection_adm_projekts_phase_path(projekt_phase))

      expect([online, box, ai, protection]).to all(be_present)
      expect([online, box, ai, protection]).to eq [online, box, ai, protection].sort
    end

    it "does not show what stays on the overview" do
      page = tab

      expect(page).not_to have_text("Vorschau öffnen")
      expect(page).not_to have_text("Umfrage schließen")
      expect(page).not_to have_text("Neue Runde starten")
    end

    it "refuses a user without permission like the overview" do
      login_as(create(:user))

      get mitmachbox_settings_adm_projekts_phase_path(projekt_phase)
      settings_status = response.status
      get mitmachbox_overview_adm_projekts_phase_path(projekt_phase)

      expect(settings_status).not_to eq 200
      expect(settings_status).to eq response.status
    end

    context "when Mitmachbox is not configured" do
      before { allow(Mitmachbox).to receive(:configured?).and_return(false) }

      it "shows the unconfigured state" do
        expect(tab).to have_text(I18n.t("adm.projekts.phases.mitmachbox_survey.unconfigured_title", locale: :de))
      end
    end

    context "when the phase has no survey yet" do
      let(:projekt_phase) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }

      it "offers to create the survey" do
        expect(tab).to have_text(I18n.t("adm.projekts.phases.mitmachbox_survey.missing_title", locale: :de))
      end
    end

    context "when the survey no longer exists on the platform" do
      before { allow(surveys).to receive(:find).and_raise(Mitmachbox::NotFoundError) }

      it "offers a new survey" do
        expect(tab).to have_text(I18n.t("adm.projekts.phases.mitmachbox_survey.lost_title", locale: :de))
      end
    end

    it "shows a platform error from loading the survey on the tab" do
      allow(surveys).to receive(:find).and_raise(platform_error("codes_off"))

      expect(tab).to have_text(I18n.t("adm.projekts.mitmachbox.errors.codes_off", locale: :de))
    end
  end

  describe "box participation numbers" do
    it "offers the toggle with its German label" do
      expect(tab).to have_text("Teilnahmezahlen auf der Box zeigen")
    end

    it "sends box_participation to the platform and returns to the settings tab" do
      patch mitmachbox_box_participation_adm_projekts_phase_path(projekt_phase), params: { box_participation: "true" }

      expect(surveys).to have_received(:update).with(survey_id, box_participation: true)
      expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
    end

    it "returns to the settings tab when the platform refuses" do
      allow(surveys).to receive(:update).and_raise(platform_error("foreign_project", klass: Mitmachbox::ForbiddenError))

      patch mitmachbox_box_participation_adm_projekts_phase_path(projekt_phase), params: { box_participation: "true" }

      expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.foreign_project", locale: :de)
    end

    it "sends false when switched off" do
      patch mitmachbox_box_participation_adm_projekts_phase_path(projekt_phase), params: { box_participation: "false" }

      expect(surveys).to have_received(:update).with(survey_id, box_participation: false)
    end
  end

  describe "duplicate protection" do
    it "offers the three levels with their labels and hint" do
      page = tab

      expect(page).to have_field("Offen", type: "radio")
      expect(page).to have_field("Bestätigung", type: "radio")
      expect(page).to have_field("Teilnahmecodes", type: "radio")
      expect(page).to have_field("Unbestätigte Antworten mitzählen", type: "checkbox", visible: :all)
      expect(page).to have_text("Gezählt werden Antworten angemeldeter Personen.")
      hint = "Auch Antworten ohne Bestätigung oder Code zählen im Ergebnis, sonst nur bestätigte."
      expect(page).to have_css("#count_unconfirmed_hint", visible: :all, text: hint)
    end

    # The script shows each wrapper only for the levels in its data-show-for.
    def wrapper(page, field)
      page.find_field(field, visible: :all).ancestor("[data-show-for]", visible: :all)
    end

    {
      "open" => { stage: true, count: true },
      "confirmation" => { stage: false, count: false },
      "codes" => { stage: true, count: false }
    }.each do |level, hidden|
      context "with the protection on #{level}" do
        let(:protection) { level }

        shown = ->(off) { off ? "hidden" : "shown" }

        it "renders the stage #{shown.call(hidden[:stage])}, the counting #{shown.call(hidden[:count])}" do
          page = tab
          stage = wrapper(page, "Registrierte Konten")
          count = wrapper(page, "Unbestätigte Antworten mitzählen")

          expect(stage["data-show-for"]).to eq "confirmation"
          expect(stage["hidden"].nil?).to be !hidden[:stage]
          expect(count["data-show-for"]).to eq "confirmation codes"
          expect(count["hidden"].nil?).to be !hidden[:count]
        end
      end
    end

    it "checks the current level" do
      expect(tab).to have_checked_field("Offen")
    end

    it "sends the right body" do
      patch mitmachbox_protection_adm_projekts_phase_path(projekt_phase),
            params: { duplicate_protection: "codes", count_unconfirmed: "1" }

      expect(surveys).to have_received(:update_protection)
        .with(survey_id, duplicate_protection: "codes", count_unconfirmed: true)
      expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
    end

    it "drops the cached citizen form so it asks for the new protection at once" do
      allow(Mitmachbox::PublicSurveyService).to receive(:expire!)

      patch mitmachbox_protection_adm_projekts_phase_path(projekt_phase),
            params: { duplicate_protection: "codes", count_unconfirmed: "0" }

      expect(Mitmachbox::PublicSurveyService).to have_received(:expire!).with(survey_id)
    end

    it "sends the checkbox as false when it is off" do
      patch mitmachbox_protection_adm_projekts_phase_path(projekt_phase),
            params: { duplicate_protection: "confirmation", count_unconfirmed: "0" }

      expect(surveys).to have_received(:update_protection)
        .with(survey_id, duplicate_protection: "confirmation", count_unconfirmed: false)
    end

    it "does not send an unknown level" do
      patch mitmachbox_protection_adm_projekts_phase_path(projekt_phase),
            params: { duplicate_protection: "bogus", count_unconfirmed: "0" }

      expect(surveys).not_to have_received(:update_protection)
      expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
    end

    context "when the survey is running" do
      let(:locked) { true }
      let(:protection) { "confirmation" }

      it "shows the current value read-only with the reason, and no form or disabled input" do
        page = tab

        expect(page).to have_css("p.kern-body.fw-semibold", text: "Bestätigung")
        expect(page).to have_css("p.kern-body--small .material-symbols-outlined", text: "lock")
        expect(page).to have_css("p.kern-body--small", text: "Der Schutz lässt sich nur ändern, solange die Umfrage nicht läuft.")
        expect(page).not_to have_css("form[action='#{mitmachbox_protection_adm_projekts_phase_path(projekt_phase)}']")
        expect(page).not_to have_css("input[disabled]")
        expect(page).not_to have_field("Offen", type: "radio")
        expect(page).not_to have_field("Unbestätigte Antworten mitzählen", type: "checkbox")
        expect(page).not_to have_text("Unbestätigte Antworten zählen mit")
      end

      context "with unconfirmed answers counted" do
        let(:project) do
          { "id" => 3, "duplicate_protection" => protection, "count_unconfirmed" => true,
            "duplicate_protection_locked" => true }
        end

        it "says so in one line" do
          expect(tab).to have_css("p.kern-body", text: "Unbestätigte Antworten zählen mit")
        end
      end
    end

    context "when the survey is not running" do
      it "shows the form with radios, checkbox and save button, and no lock text" do
        page = tab

        expect(page).to have_css("form[action='#{mitmachbox_protection_adm_projekts_phase_path(projekt_phase)}']")
        expect(page).to have_field("Offen", type: "radio", disabled: false)
        expect(page).to have_field("Unbestätigte Antworten mitzählen", type: "checkbox", disabled: false,
                                                                         visible: :all)
        expect(page).to have_css("button", text: "Speichern")
        expect(page).not_to have_text("Der Schutz lässt sich nur ändern, solange die Umfrage nicht läuft.")
      end
    end

    context "when the platform refuses the change as locked" do
      before do
        allow(surveys).to receive(:update_protection).and_raise(platform_error("duplicate_protection_locked"))
      end

      it "shows the message and does not fail" do
        allow(Mitmachbox::PublicSurveyService).to receive(:expire!)

        patch mitmachbox_protection_adm_projekts_phase_path(projekt_phase),
              params: { duplicate_protection: "codes", count_unconfirmed: "0" }

        expect(Mitmachbox::PublicSurveyService).not_to have_received(:expire!)

        expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
        follow_redirect!
        expect(response.body).to include("Der Schutz lässt sich nur ändern, solange die Umfrage nicht läuft.")
      end
    end
  end

  describe "row layout" do
    let(:protection) { "codes" }

    it "draws every row like the plain switches: title line, description and control columns, divider" do
      page = tab

      row_titles = page.all(".kern-title--small.mb-3").map(&:text)
      expect(row_titles).to include("Teilnahmezahlen auf der Box", "Schutz vor Mehrfachstimmen", "Teilnahmecodes")
      expect(page).to have_css(".kern-row .kern-col-md-5 p.kern-body.mb-3.mb-md-0", text: "Die Box zeigt nach dem Danke")
      expect(page).to have_css(".kern-row .kern-col-md-10 hr.kern-divider")
    end

    it "uses the lengthened texts" do
      expect(I18n.t("adm.projekts.phases.mitmachbox_overview.box_participation_text", locale: :de))
        .to eq "Die Box zeigt nach dem Danke, wie viele Personen schon mitgemacht haben. " \
               "Das macht sichtbar, dass die Beteiligung lebt, und lädt Vorbeigehende ein, ebenfalls mitzumachen."
      expect(I18n.t("adm.projekts.phases.mitmachbox_overview.box_participation_label", locale: :de))
        .to eq "Teilnahmezahlen auf der Box zeigen"
      expect(I18n.t("adm.projekts.phases.mitmachbox_overview.codes_summary", total: 2, used: 1, device: 0, web: 1, locale: :en))
        .to eq "2 codes, 1 used (box 0, online 1)"
    end
  end

  describe "confirmation basis" do
    let(:protection) { "confirmation" }
    let(:protection_path) { mitmachbox_protection_adm_projekts_phase_path(projekt_phase) }

    def save_protection(level, stage)
      patch protection_path,
            params: { duplicate_protection: level, count_unconfirmed: "0", confirmation_level: stage }
    end

    it "asks under Bestätigung, in the same form, which accounts count, registered by default" do
      form = tab.find("form[action='#{protection_path}']")

      stage = form.find("[data-show-for='confirmation'] fieldset", text: "Wer gilt als bestätigt")
      expect(stage).to have_checked_field("Registrierte Konten", visible: :all)
      expect(stage).to have_field("Nur verifizierte Konten", type: "radio", visible: :all)
      expect(tab).to have_css("form button", text: "Speichern", count: 1)
    end

    it "saves the stage together with the protection" do
      save_protection("confirmation", "verified")

      expect(surveys).to have_received(:update_protection)
        .with(survey_id, duplicate_protection: "confirmation", count_unconfirmed: false)
      expect(confirmation_value).to eq "verified"
      expect(projekt_phase.reload.confirmation_level).to eq "verified"
      expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
    end

    it "shows the saved choice" do
      projekt_phase.settings.find_by!(key: "feature.mitmachbox.confirmation_level").update!(value: "verified")

      expect(tab).to have_checked_field("Nur verifizierte Konten", visible: :all)
    end

    it "keeps the stage when another level is saved" do
      save_protection("codes", "verified")

      expect(projekt_phase.reload.confirmation_level).to eq "registered"
    end

    it "sends nothing for an unknown stage" do
      save_protection("confirmation", "bogus")

      expect(surveys).not_to have_received(:update_protection)
      expect(confirmation_value).not_to eq "bogus"
      expect(projekt_phase.reload.confirmation_level).to eq "registered"
      expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
    end

    it "keeps the stage when the platform refuses the protection" do
      allow(surveys).to receive(:update_protection).and_raise(platform_error("duplicate_protection_locked"))

      save_protection("confirmation", "verified")

      expect(projekt_phase.reload.confirmation_level).to eq "registered"
    end

    it "creates the setting for a phase that predates it" do
      projekt_phase.settings.where(key: "feature.mitmachbox.confirmation_level").delete_all

      expect(tab).to have_checked_field("Registrierte Konten", visible: :all)
      save_protection("confirmation", "verified")

      expect(confirmation_value).to eq "verified"
    end

    it "has no form of its own any more" do
      expect(tab).to have_css("form[action='#{protection_path}']", count: 1)
      expect(tab).not_to have_text("Bestimmt, welche Konten bei der Stufe Bestätigung zählen")
    end

    context "when the survey is running" do
      let(:locked) { true }

      it "shows the stage read-only beside the protection" do
        projekt_phase.settings.find_by!(key: "feature.mitmachbox.confirmation_level")
                     .update!(value: "verified")

        expect(tab).to have_css("p.kern-body", text: "Wer gilt als bestätigt: Nur verifizierte Konten")
        expect(tab).not_to have_field("Nur verifizierte Konten", visible: :all)
      end
    end

    context "when the survey is running on codes" do
      let(:locked) { true }
      let(:protection) { "codes" }

      it "does not name a stage" do
        expect(tab).not_to have_text("Wer gilt als bestätigt")
      end
    end

    it "treats an empty value as registered" do
      projekt_phase.settings.find_by!(key: "feature.mitmachbox.confirmation_level").update!(value: "")

      expect(projekt_phase.reload.confirmation_level).to eq "registered"
    end

    it "is part of the settings new phases and existing phases receive" do
      expect(ProjektPhaseSetting.defaults["ProjektPhase::MitmachboxPhase"])
        .to include("feature.mitmachbox.confirmation_level": "registered")
    end
  end

  describe "AI analysis of free texts" do
    let(:ai_key) { "feature.mitmachbox.ai_open_answers" }
    let(:ai_label) { I18n.t("projekt_phase_setting.mitmachbox_phase.feature.mitmachbox.ai_open_answers", locale: :de) }
    let(:ai_available) { true }
    let(:ai_provider) { "mistral" }

    before do
      allow(Ai::Settings).to receive(:ai_available?).and_return(ai_available)
      allow(Ai::Settings).to receive(:current_llm_provider).and_return(ai_provider)
    end

    it "shows the switch with label, AVV description and the provider line when AI is available" do
      page = tab

      expect(page).to have_text("Freitexte mit KI auswerten")
      expect(page).to have_text("Auftragsverarbeitungsvertrag (AVV)")
      expect(page).to have_text("KI-Anbieter dieser Instanz: Mistral AI")
    end

    it "puts the provider line inside the switch row, directly under the AVV description" do
      page = tab
      row = page.find(".attribute-editor-component", text: "Freitexte mit KI auswerten")
      description = row.find("p[id$='_description']")

      expect(description.text).to match(/Auftragsverarbeitungsvertrag \(AVV\).*KI-Anbieter dieser Instanz: Mistral AI/m)
      expect(description).to have_css("span.d-block", text: "KI-Anbieter dieser Instanz: Mistral AI")
      expect(row).not_to have_text("Teilnahmezahlen auf der Box")
      expect(page.native.to_html).to match(/Teilnahmezahlen auf der Box.*KI-Anbieter dieser Instanz: Mistral AI/m)
    end

    it "does not render the provider line as a loose paragraph outside the row" do
      page = tab

      expect(page).not_to have_css("section > p", text: "KI-Anbieter dieser Instanz:")
      expect(page.native.to_html.scan("KI-Anbieter dieser Instanz:").size).to eq(1)
    end

    it "keeps the provider line after the switch was toggled through the attribute endpoint" do
      setting = projekt_phase.settings.find_by!(key: ai_key)
      patch adm_attribute_path(record_type: "projekt_phase_setting", id: setting.id),
            params: { attribute: "value", kind: "boolean",
                      field_token: Adm::AttributeEditorToken.generate(setting, "value", "boolean"),
                      projekt_phase_setting: { value: "true" } },
            as: :turbo_stream

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("KI-Anbieter dieser Instanz: Mistral AI")
      expect(response.body).to include("Auftragsverarbeitungsvertrag (AVV)")
    end

    context "with a custom endpoint" do
      let(:endpoint) { "https://llm.kunde.example/v1" }

      before { Setting["ai.llm_api_endpoint"] = endpoint }

      after { Setting["ai.llm_api_endpoint"] = nil }

      it "names the service instead of the provider and never shows the endpoint" do
        page = tab

        expect(page).to have_text("KI-Anbieter dieser Instanz: OpenAI-kompatibler Dienst (eigener Endpunkt)")
        expect(page).not_to have_text("Mistral AI")
        expect(response.body).not_to include("llm.kunde.example")
      end

      context "with the provider ollama" do
        let(:ai_provider) { "ollama" }

        it "keeps the provider name" do
          expect(tab).to have_text("KI-Anbieter dieser Instanz: Ollama (selbst betrieben)")
        end
      end

      it "shows the English label in English" do
        admin.update_column(:locale, "en")

        expect(tab).to have_text("AI provider of this instance: OpenAI-compatible service (own endpoint)")
      end
    end

    it "shows the provider name when the endpoint is empty" do
      Setting["ai.llm_api_endpoint"] = ""

      expect(tab).to have_text("KI-Anbieter dieser Instanz: Mistral AI")
    end

    it "falls back to the raw provider name for one without a translation" do
      allow(Ai::Settings).to receive(:current_llm_provider).and_return("newcomer")

      expect(tab).to have_text("KI-Anbieter dieser Instanz: newcomer")
    end

    context "without AI" do
      let(:ai_available) { false }

      it "shows neither switch nor provider line" do
        page = tab

        expect(page).not_to have_text(ai_label)
        expect(page).not_to have_text("KI-Anbieter dieser Instanz")
        expect(page).not_to have_text("Auftragsverarbeitungsvertrag (AVV)")
      end
    end

    it "renders for a phase that has no setting row yet" do
      projekt_phase.settings.where(key: ai_key).delete_all

      page = tab

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_text(ai_label)
      expect(page).not_to have_text("KI-Anbieter dieser Instanz")
    end

    it "is part of the settings new phases and existing phases receive, off by default" do
      expect(ProjektPhaseSetting.defaults["ProjektPhase::MitmachboxPhase"]).to include("#{ai_key}": "")
    end
  end

  describe "access codes" do
    context "with the protection not on codes" do
      let(:protection) { "confirmation" }

      it "hides the block and does not load the codes" do
        page = tab

        expect(page).not_to have_text("Codes erzeugen")
        expect(access_codes).not_to have_received(:list)
      end
    end

    context "with the protection on codes" do
      let(:protection) { "codes" }

      it "shows the summary, the form and the batches" do
        page = tab

        expect(page).to have_css("button", text: "Codes erzeugen")
        expect(page).to have_field("count", type: "number")
        expect(page).to have_css("p.kern-body", text: "150 Codes, davon 12 verwendet (Box 5, online 7)")
        expect(page).not_to have_text("Codes insgesamt")
        [1, 2].each do |batch|
          expect(page).to have_css("a[href='#{mitmachbox_access_code_pdf_adm_projekts_phase_path(projekt_phase, batch: batch)}']",
                                   text: "PDF herunterladen")
        end
      end

      it "offers deleting only for unused batches" do
        page = tab

        expect(page).to have_css("form[action='#{mitmachbox_access_code_batch_adm_projekts_phase_path(projekt_phase, batch: 2)}']")
        expect(page).not_to have_css("form[action='#{mitmachbox_access_code_batch_adm_projekts_phase_path(projekt_phase, batch: 1)}']")
      end

      it "shows a platform error on the codes list instead of failing" do
        allow(access_codes).to receive(:list).and_raise(platform_error("codes_off"))

        expect(tab).to have_text(I18n.t("adm.projekts.mitmachbox.errors.codes_off", locale: :de))
      end

      it "creates codes" do
        post mitmachbox_access_codes_adm_projekts_phase_path(projekt_phase), params: { count: "40" }

        expect(access_codes).to have_received(:create).with(survey_id, count: 40)
        expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
      end

      it "does not send a count outside 1..2000" do
        ["0", "2001", "", "abc"].each do |count|
          post mitmachbox_access_codes_adm_projekts_phase_path(projekt_phase), params: { count: count }

          expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
        end

        expect(access_codes).not_to have_received(:create)
      end

      it "maps the platform's too_many and codes_off refusals" do
        allow(access_codes).to receive(:create).and_raise(platform_error("codes_off"))

        post mitmachbox_access_codes_adm_projekts_phase_path(projekt_phase), params: { count: "5" }

        expect(flash[:alert]).to eq "Teilnahmecodes sind nur bei der Stufe Teilnahmecodes möglich."
      end

      it "downloads a batch as a PDF that sends people to the survey on this platform" do
        projekt_phase.settings.find_by!(key: "feature.general.answer_survey_online").update!(value: "active")

        get mitmachbox_access_code_pdf_adm_projekts_phase_path(projekt_phase, batch: 2)

        page_link = page_url(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id)
        expect(access_codes).to have_received(:pdf).with(survey_id, "2", online_url: page_link)
        expect(response.media_type).to eq "application/pdf"
        expect(response.headers["Content-Disposition"]).to include("attachment")
        expect(response.body).to eq "%PDF-1.4 fake"
      end

      it "prints no online address while the survey is not answered online" do
        get mitmachbox_access_code_pdf_adm_projekts_phase_path(projekt_phase, batch: 2)

        expect(access_codes).to have_received(:pdf).with(survey_id, "2", online_url: nil)
      end

      it "deletes an unused batch" do
        delete mitmachbox_access_code_batch_adm_projekts_phase_path(projekt_phase, batch: 2)

        expect(access_codes).to have_received(:destroy).with(survey_id, "2")
        expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
      end

      it "does not pass on a batch that is not a number" do
        ["..", ".", "1/2", "abc", ""].each do |batch|
          delete mitmachbox_access_code_batch_adm_projekts_phase_path(projekt_phase, batch: batch)

          expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
          expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.not_found", locale: :de)

          get mitmachbox_access_code_pdf_adm_projekts_phase_path(projekt_phase, batch: batch)

          expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
          expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.not_found", locale: :de)
        end

        expect(access_codes).not_to have_received(:destroy)
        expect(access_codes).not_to have_received(:pdf)
      end

      it "keeps a used batch and says so" do
        allow(access_codes).to receive(:destroy).and_raise(platform_error("batch_used"))

        delete mitmachbox_access_code_batch_adm_projekts_phase_path(projekt_phase, batch: 1)

        expect(response).to redirect_to(mitmachbox_settings_adm_projekts_phase_path(projekt_phase))
        expect(flash[:alert]).to eq "Dieser Stapel wurde schon verwendet und bleibt erhalten."
      end
    end
  end

  describe "street scene" do
    let(:start_view) { projekt_phase.settings.find_by!(key: ProjektPhase::MitmachboxPhase::START_VIEW_KEY) }
    let(:backdrop) { projekt_phase.settings.find_by!(key: ProjektPhase::MitmachboxPhase::SCENE_BACKDROP_KEY) }

    def editor(record, attribute)
      tab.find("turbo-frame##{ActionView::RecordIdentifier.dom_id(record, attribute)}")
    end

    it "asks what the survey opens with, the Tafel chosen" do
      row = editor(start_view, :value)

      expect(row).to have_text("Standardansicht der Online-Umfrage")
      expect(row).to have_text("Auf dem Telefon öffnet immer das Formular")
      expect(row).to have_select(with_options: ["Mitmachbox an der Tafel", "Formular"])
      expect(row).to have_css("option[selected][value='tafel']")
    end

    it "offers the three streets behind the board, the market place chosen" do
      row = editor(backdrop, :value)

      expect(row).to have_text("Hintergrund hinter der Tafel")
      expect(row).to have_select(with_options: %w[Marktplatz Fußgängerzone Park])
      expect(row).to have_css("option[selected][value='marktplatz']")
    end

    it "shows the saved choices" do
      start_view.update!(value: "formular")
      backdrop.update!(value: "park")

      expect(editor(start_view, :value)).to have_css("option[selected][value='formular']")
      expect(editor(backdrop, :value)).to have_css("option[selected][value='park']")
    end

    it "takes a photo of the place, blurred in the browser before it is sent" do
      page = tab
      wrapper = page.find("[data-controller='adm--mitmachbox-backdrop']")

      expect(wrapper).to have_text("Eigenes Foto für den Hintergrund")
      expect(wrapper).to have_text("das scharfe Original verlässt Ihren Rechner nicht")
      expect(wrapper).to have_css("input[type='file']", visible: :all)
      expect(wrapper["data-action"]).to eq "change->adm--mitmachbox-backdrop#blur:capture"
      expect(wrapper["data-adm--mitmachbox-backdrop-too-small-value"])
        .to eq "Das Foto ist zu klein. Es muss mindestens 800 Pixel breit sein."
      expect(wrapper["data-adm--mitmachbox-backdrop-unreadable-value"]).to be_present
    end

    it "stands between the online switch and the box participation" do
      html = tab.native.to_html
      online = html.index("Umfrage zusätzlich online beantwortbar")
      scene = html.index("Standardansicht der Online-Umfrage")
      photo = html.index("Eigenes Foto für den Hintergrund")
      box = html.index("Teilnahmezahlen auf der Box zeigen")

      expect([online, scene, photo, box]).to all(be_present)
      expect([online, scene, photo, box]).to eq [online, scene, photo, box].sort
    end

    it "leaves the rows out for a phase that predates the settings" do
      projekt_phase.settings.where(key: [ProjektPhase::MitmachboxPhase::START_VIEW_KEY,
                                         ProjektPhase::MitmachboxPhase::SCENE_BACKDROP_KEY]).destroy_all

      page = tab

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_text("Standardansicht der Online-Umfrage")
      expect(page).not_to have_text("Hintergrund hinter der Tafel")
      expect(page).not_to have_css("[data-controller='adm--mitmachbox-backdrop']")
    end

    it "is part of the settings new phases and existing phases receive" do
      defaults = ProjektPhaseSetting.defaults["ProjektPhase::MitmachboxPhase"]

      expect(defaults[ProjektPhase::MitmachboxPhase::START_VIEW_KEY.to_sym]).to eq "tafel"
      expect(defaults[ProjektPhase::MitmachboxPhase::SCENE_BACKDROP_KEY.to_sym]).to eq "marktplatz"
    end

    it "has every text in German and English" do
      setting = "projekt_phase_setting.mitmachbox_phase.selectable_setting.general"
      editor = "adm.attribute_editor.projekt_phase.scene_backdrop_image"
      scene = "adm.projekts.phases.mitmachbox_scene"
      keys = %w[start_view start_view_description start_view_options.tafel start_view_options.formular
                scene_backdrop scene_backdrop_description scene_backdrop_options.marktplatz
                scene_backdrop_options.fussgaengerzone
                scene_backdrop_options.park].map { |key| "#{setting}.#{key}" } +
             %w[label description].map { |key| "#{editor}_#{key}" } +
             %w[unreadable too_small image_type image_size].map { |key| "#{scene}.#{key}" }

      %i[de en].each do |locale|
        keys.each { |key| expect(I18n.t(key, locale: locale, megabytes: 3, raise: true)).to be_present }
      end
    end
  end

  describe "ending the survey" do
    it "is not offered here, it lives on the overview" do
      page = tab

      expect(page).not_to have_text("Umfrage archivieren")
      expect(page).not_to have_text("Umfrage beenden")
      expect(page).not_to have_css("form[action='#{mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "archived")}']")
    end
  end

  describe "online answering text" do
    it "no longer promises answering without sign-in" do
      text = I18n.t("projekt_phase_setting.mitmachbox_phase.feature.general.answer_survey_online_description", locale: :de)

      expect(text).to eq "Ermöglicht, die Umfrage zusätzlich online auf der Projektseite zu beantworten; " \
                         "wer teilnehmen darf, regelt der Schutz vor Mehrfachstimmen."
    end
  end

  describe "error texts" do
    it "has an English text for every new code" do
      I18n.with_locale(:en) do
        %w[duplicate_protection_locked invalid_duplicate_protection codes_off batch_used invalid_count too_many].each do |key|
          expect(I18n.t("adm.projekts.mitmachbox.errors.#{key}", raise: true)).to be_present
        end
      end
    end
  end
end
