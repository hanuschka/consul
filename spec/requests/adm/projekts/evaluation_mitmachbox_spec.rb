require "rails_helper"
require "mitmachbox/error"

# The evaluation of a Mitmachbox phase on the admin page (live figures from the
# platform, stored figures when it is not reachable), in the PDF and in the
# public footer (stored figures only, never a call to the platform).
describe "Mitmachbox phase in the project evaluation", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:survey_id) { phase.mitmachbox_survey_id }
  let(:live_text) { I18n.t("adm.projekts.projekts.evaluation.view_tabs.poll_stats_live", locale: :de) }

  let(:question) do
    { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
      "required" => true, "answered" => 40, "reached" => 40, "open_answer_count" => 0,
      "options" => [
        { "id" => 111, "position" => 1, "label" => "Gut", "open_answer" => false, "count" => 30,
          "count_by_source" => { "device" => 20, "web" => 10 } },
        { "id" => 112, "position" => 2, "label" => "Schlecht", "open_answer" => false, "count" => 10,
          "count_by_source" => { "device" => 10, "web" => 0 } }
      ] }
  end
  let(:stored_stats) do
    { "linked" => true, "published" => true, "survey_id" => survey_id, "responses_total" => 40,
      "responses_device" => 30, "responses_web" => 10, "places_count" => 1, "days_count" => 3, "languages_count" => 1,
      "open_text_count" => 0,
      "results" => { "version" => { "id" => 5 }, "responses_total" => 40,
                     "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 },
                     "hourly" => [{ "hour" => "2026-11-10T09:00", "count" => 3 },
                                  { "hour" => "2026-11-12T14:00", "count" => 2 },
                                  { "hour" => "2026-11-27T10:00", "count" => 35 }],
                     "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 30 },
                                    { "source" => "web", "location" => nil, "count" => 10 }],
                     "languages" => [{ "language" => "de", "count" => 40 }], "questions" => [question] },
      "report" => { "hourly" => { "channels" => [{ "source" => "device", "location" => "Rathaus",
                                                   "counts" => [0] * 9 + [30] + [0] * 14 }] },
                    "crosstabs" => [] } }
  end

  let(:live_results) do
    { "version" => { "id" => 5, "version_number" => 2, "published_at" => "2026-11-20T08:00:00Z", "languages" => [] },
      "responses_total" => 99, "responses_total_by_source" => { "device" => 90, "web" => 9 },
      "first_captured_at" => "2026-11-14T09:30:00Z", "last_captured_at" => "2026-11-27T13:10:00Z",
      "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 13 + [99] },
      "hourly" => [], "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 90 }],
      "languages" => [{ "language" => "de", "count" => 99 }], "questions" => [question.merge("answered" => 99)] }
  end
  let(:live_report) { { "hourly" => { "time_zone" => "Europe/Berlin", "channels" => [] }, "crosstabs" => [] } }

  let(:results_resource) { instance_double(Mitmachbox::Resources::Results, find: live_results) }
  let(:reports_resource) { instance_double(Mitmachbox::Resources::Reports, find: live_report) }
  let(:client) { instance_double(Mitmachbox::Client, results: results_resource, reports: reports_resource) }

  let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current) }
  let!(:row) do
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, generated_at: Time.current,
      data: { "phase_id" => phase.id, "phase_title" => "Marktplatz", "phase_type" => "ProjektPhase::MitmachboxPhase",
              "regular_generated_at" => Time.current.iso8601, "stats" => stored_stats }
    )
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  describe "the admin page of the phase" do
    let(:path) { evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id) }

    before { login_as(admin) }

    def page
      get path
      Capybara.string(response.body)
    end

    it "shows the live figures with the badge" do
      page = page()

      expect(response).to have_http_status(:ok)
      expect(page).to have_css(".phase-key-metrics-card__value", text: "99")
      expect(page).not_to have_css(".phase-key-metrics-card__value", text: /\A40\z/)
      expect(page).to have_css(".adm-evaluation-view-tabs--date.-live", text: live_text)
      expect(results_resource).to have_received(:find).with(survey_id)
    end

    it "shows every section like the tab Ergebnisse: heading and one sentence, no cards, the tabs on top" do
      page = page()
      scope = "adm.projekts.projekts.evaluation.mitmachbox"

      %w[kpis channels questions].each do |key|
        expect(page).to have_css("h2.kern-title", text: I18n.t("#{scope}.titles.#{key}", locale: :de), count: 1)
        expect(page).to have_css("p.kern-body--muted", text: I18n.t("#{scope}.hints.#{key}", locale: :de), count: 1)
      end
      expect(page).not_to have_css(".phase-header")
      expect(page).not_to have_css(".phase-segments-card")
      expect(page).not_to have_css(".evaluation-stat-card")
      expect(page).to have_css("custom-tabs[data-adm--evaluation-tabs-bar-first-value='true']")
    end

    it "draws the figures and charts in the backend blue instead of the phase colour" do
      page = page()

      expect(page).to have_css(".phase-key-metrics-card__icon[style*='#1A3CA3']")
      expect(page).to have_css(".mitmachbox-evaluation[style*='#1A3CA3']")
      expect(page).not_to have_css("[style*='#0E7490']")
    end

    it "says next to the regenerate button that the page is live and when the footer follows" do
      note = page.find(".adm-evaluation-view-tabs__auto-note")

      expect(note).to have_text I18n.t("adm.projekts.projekts.evaluation.mitmachbox.live_note", locale: :de)
      hourly = I18n.t("adm.projekts.projekts.evaluation.regenerate_auto_hourly_note", locale: :de)
      expect(note).not_to have_text hourly
      expect(I18n.t("adm.projekts.projekts.evaluation.mitmachbox.live_note", locale: :de)).to eq(
        "Hier sehen Sie die Antworten live. Der Projekt-Footer übernimmt neue Antworten stündlich, " \
        "mit „Statistiken neu generieren“ sofort."
      )
    end

    it "keeps the hourly note when the platform is down and the page shows the stored figures" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError)

      expect(page.find(".adm-evaluation-view-tabs__auto-note"))
        .to have_text I18n.t("adm.projekts.projekts.evaluation.regenerate_auto_hourly_note", locale: :de)
    end

    it "links the CSV export of the results" do
      expect(page).to have_css(
        "a[href='#{mitmachbox_results_export_adm_projekts_phase_path(phase)}']",
        text: "Alle Antworten als CSV"
      )
    end

    describe "the AI analysis" do
      let(:finding) do
        { "label" => "Zustimmung", "title" => "Hohe Zustimmung zum Platz",
          "body" => "<strong>30 von 40</strong> finden den Platz gut.", "sentiment" => "positive", "references" => [] }
      end

      before do
        row.update!(data: row.data.merge("ai_generated_at" => Time.current.iso8601, "key_findings" => [finding]))
      end

      it "has no tab for the AI analysis without AI" do
        allow(Ai::Settings).to receive(:ai_available?).and_return(false)

        page = page()

        expect(page).to have_css("custom-tab[for='stats']")
        expect(page).not_to have_css("custom-tab[for='ai']")
        expect(page).not_to have_css("section[data-section='key_findings'], section[data-section='ai_questions']")
        expect(page).not_to have_text "Hohe Zustimmung zum Platz"
      end

      it "shows the KI tab with Zentrale Erkenntnisse when AI is available and findings exist" do
        allow(Ai::Settings).to receive(:ai_available?).and_return(true)

        page = page()

        expect(page).to have_css("custom-tab[for='ai']", text: "KI-Analyse")
        findings = page.find("custom-tab-panel[for='ai'] > section[data-section='key_findings']")
        expect(findings).to have_text "Zentrale Erkenntnisse"
        expect(findings).to have_css(".insight-title", text: "Hohe Zustimmung zum Platz")
        expect(page).to have_css("custom-tab-panel[for='ai'] > section[data-section='ai_questions'] form textarea[name='question']")
      end

      it "speaks of the survey's answers in the question box, not of proposals" do
        allow(Ai::Settings).to receive(:ai_available?).and_return(true)
        phase.stat_questions.create!(question: "Wie viele fanden den Platz gut?", status: :pending)

        box = page().find("custom-tab-panel[for='ai'] > section[data-section='ai_questions']")

        expect(box).to have_text "Stellen Sie eigene Fragen zu den Antworten dieser Umfrage"
        expect(box.find("textarea[name='question']")["placeholder"])
          .to eq "Geben Sie Ihre Frage zu den Antworten ein …"
        expect(box).to have_text "Ich prüfe die Zahlen der Umfrage und antworte in Kürze."
        expect(box).not_to have_text "Vorschläge"
      end
    end

    describe "the regeneration of the AI analysis" do
      let(:ai_url) { regenerate_phase_ai_stats_adm_projekts_projekt_path(projekt, phase_id: phase.id) }

      it "answers 422 ai_not_available for a Mitmachbox phase without AI: the row keeps its state, no job" do
        allow(Ai::Settings).to receive(:ai_available?).and_return(false)

        before_state = row.reload.attributes.slice("status", "data", "generated_at")

        post ai_url

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body).to eq("error" => "ai_not_available")
        expect(row.reload.attributes.slice("status", "data", "generated_at")).to eq before_state
        expect(row).to be_completed
        expect(ProjektEvaluations::RegeneratePhaseAiStatsJob).not_to have_been_enqueued
      end

      it "enqueues RegeneratePhaseAiStatsJob for a Mitmachbox phase with AI" do
        allow(Ai::Settings).to receive(:ai_available?).and_return(true)

        expect { post ai_url }.to have_enqueued_job(ProjektEvaluations::RegeneratePhaseAiStatsJob).with(row.id)

        expect(response).to have_http_status(:ok)
        expect(row.reload).to be_processing
      end

      it "still starts the regular regeneration of the phase" do
        expect { post regenerate_phase_regular_stats_adm_projekts_projekt_path(projekt, phase_id: phase.id) }
          .to have_enqueued_job(ProjektEvaluations::RegeneratePhaseRegularStatsJob)

        expect(row.reload).to be_processing
      end
    end

    describe "for a user who may read the project but not change it" do
      let(:crosstab) do
        { "question" => "q-1", "by" => "channel", "question_id" => 11, "question_prompt" => "Wie gefällt Ihnen der Platz?",
          "by_label" => "Erhebungsort", "options" => [{ "id" => 111, "label" => "Gut" }],
          "rows" => [{ "key" => "web", "label" => "Online", "n" => 20, "counts" => [16] }], "highlight" => nil }
      end

      before do
        open_question = question.merge("id" => 12, "prompt" => "Was fehlt?", "open_answer_count" => 5)
        allow(results_resource).to receive(:find).and_return(live_results.merge("questions" => [question, open_question]))
        allow(reports_resource).to receive(:find).and_return(
          live_report.merge("crosstabs" => [crosstab],
                            "settings" => { "pinned_crosstabs" => [], "max_pinned" => 12 },
                            "questions" => [{ "id" => 11, "lineage_key" => "q-1", "demographic" => false }])
        )
      end

      it "shows the admin tools to a user who may change it" do
        page = page()

        expect(page).to have_button "Aus dem Bericht entfernen"
        expect(page).to have_css(".evaluation-stat-card.mitmachbox-crosstab", text: "Wie gefällt Ihnen der Platz?")
        expect(page).to have_css("select[name='question']")
        expect(page).to have_css("section#mitmachbox-crosstabs-#{phase.id} select[name='question']")
        expect(page).to have_css("details.mitmachbox-open-responses__fold summary",
                                 text: "Freitexte anzeigen")
        expect(page).to have_css("a[href='#{mitmachbox_results_export_adm_projekts_phase_path(phase)}']")
      end

      it "shows the tables and counts but no picker, no unpin, no free-text link and no export link" do
        allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:update?).and_return(false)

        page = page()

        expect(response).to have_http_status(:ok)
        expect(page).to have_css("h4", text: "Wie gefällt Ihnen der Platz? nach Erhebungsort")
        expect(page).to have_text "5 Freitexte"
        expect(page).not_to have_button "Aus dem Bericht entfernen"
        expect(page).not_to have_css("select[name='question']")
        expect(page).not_to have_text "Freitexte anzeigen"
        expect(page).not_to have_css("a[href*='mitmachbox_results']")
      end
    end

    it "shows the stored figures without the badge when the platform is down" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError)

      page = page()

      expect(response).to have_http_status(:ok)
      expect(page).to have_css(".phase-key-metrics-card__value", text: "40")
      expect(page).not_to have_css(".phase-key-metrics-card__value", text: "99")
      expect(page).not_to have_text live_text
      expect(page).to have_css("section[data-section='questions']")
    end

    it "shows the stored figures without the badge when the platform answers with an error" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 500))

      page = page()

      expect(response).to have_http_status(:ok)
      expect(page).to have_css(".phase-key-metrics-card__value", text: "40")
      expect(page).not_to have_text live_text
    end

    it "logs only the class of the error" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError, "geheime Antwort der Plattform")
      allow(Rails.logger).to receive(:warn)

      get path

      expect(Rails.logger).to have_received(:warn).with(a_string_including("Mitmachbox::ConnectionError"))
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including("geheime Antwort"))
    end

    it "shows the empty state of a survey without a published version" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::NotFoundError)

      page = page()

      expect(response).to have_http_status(:ok)
      expect(page).to have_text "Noch keine veröffentlichte Version der Fragen."
    end

    it "shows the empty state of a phase without a survey" do
      phase.update_column(:mitmachbox_survey_id, nil)

      page = page()

      expect(response).to have_http_status(:ok)
      expect(page).to have_text "Diese Phase ist noch mit keiner Mitmachbox-Umfrage verbunden."
      expect(client).not_to have_received(:results)
    end

    it "shows the stored figures when the platform is not configured here" do
      allow(Mitmachbox).to receive(:configured?).and_return(false)

      page = page()

      expect(response).to have_http_status(:ok)
      expect(page).to have_css(".phase-key-metrics-card__value", text: "40")
      expect(page).not_to have_text live_text
    end
  end

  describe "the PDF" do
    let(:pdf_html) { [] }

    before do
      login_as(admin)
      html = pdf_html
      allow(Grover).to receive(:new) do |source, **|
        html << source
        instance_double(Grover, to_pdf: "%PDF-1.4")
      end
    end

    it "renders the stored figures of the phase without a call to the platform and without the export link" do
      get evaluation_pdf_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/pdf"
      page = Capybara.string(pdf_html.first)
      chunks = page.all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] }
      expect(chunks).to include("phase:#{phase.id}:kpis", "phase:#{phase.id}:timeline", "phase:#{phase.id}:questions")
      expect(page).to have_css(".phase-key-metrics-card__value", text: "40")
      expect(page).to have_css(".phase-header")
      expect(page).to have_css(".phase-segments-card")
      expect(page).to have_css(".mitmachbox-evaluation[style*='#0E7490']")
      expect(page).not_to have_text(I18n.t("adm.projekts.projekts.evaluation.mitmachbox.hints.timeline", locale: :de))
      expect(page).not_to have_css("a[href*='mitmachbox_results']")
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "heads a project of Mitmachbox phases only with the answers, without contributions and supports" do
      evaluation.update!(data: { "totals" => { "total_participants" => 40, "total_contributions" => 0,
                                               "total_supports" => 0, "phases_count" => 1 } })

      get evaluation_pdf_adm_projekts_projekt_path(projekt)

      head = Capybara.string(pdf_html.first).find(".er-header-meta")
      expect(head).to have_css(".meta-item", count: 1)
      expect(head).to have_css(".meta-item .meta-value", text: "40")
      expect(head).to have_css(".meta-item .meta-label", text: "Antworten")
      expect(head).not_to have_css(".meta-divider")
    end
  end

  describe "the PDF options of the phase" do
    let(:path) { evaluation_pdf_options_adm_projekts_projekt_path(projekt, phase_id: phase.id) }
    let(:hint) { "Vorausgewählt ist, was öffentlich sichtbar ist." }

    before { login_as(admin) }

    it "names the sections like the blocks of the phase" do
      get path

      page = Capybara.string(response.body)
      label = ->(key) { page.find("#pdf_options_section_#{phase.id}_#{key}").ancestor("label") }
      expect(label.call("open_responses")).to have_text "Freitexte"
      expect(label.call("timeline")).to have_text "Verlauf der Antworten"
      expect(label.call("rounds")).to have_text "Vergleich mit früheren Runden"
      expect(page).not_to have_text "Offene Beiträge"
    end

    it "says that the public sections are preselected, once the visibility of the phase is set" do
      get path
      expect(response.body).not_to include(hint)

      ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_rounds: true)
      get path

      expect(response.body).to include(hint)
    end
  end

  describe "the phase card of the project evaluation" do
    before { login_as(admin) }

    def card_kpi
      get evaluation_adm_projekts_projekt_path(projekt)
      Capybara.string(response.body).find("#phase-#{phase.id} .adm-evaluation-row__kpi").text.squish
    end

    it "names the answers in the plural" do
      expect(card_kpi).to eq "40 Antworten"
    end

    it "names a single answer in the singular" do
      row.update!(data: row.data.merge("stats" => stored_stats.merge("responses_total" => 1)))

      expect(card_kpi).to eq "1 Antwort"
    end
  end

  describe "the visibility page" do
    let(:path) { evaluation_visibility_adm_projekts_projekt_path(projekt, phase_id: phase.id) }

    before do
      login_as(admin)
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      ProjektPhase.find(phase.id).settings
                  .find_by(key: "feature.mitmachbox.ai_open_answers").update!(value: "active")
    end

    def visibility_form
      Capybara.string(response.body).find(".evaluation-visibility-screen__form")
    end

    def switch_row(key)
      visibility_form.find("#projekt_phase_evaluation_visibilities_#{phase.id}_show_#{key}")
                     .ancestor(".evaluation-visibility-row")
    end

    it "names the switches of the phase like its blocks, with their sentences" do
      get path

      expect(switch_row("open_responses")).to have_text "Freitexte"
      expect(switch_row("open_responses")).to have_text "Die Texte selbst erscheinen nie im Bericht."
      expect(switch_row("timeline")).to have_text "Verlauf der Antworten"
      expect(switch_row("rounds")).to have_text "Vergleich mit früheren Runden"
      expect(switch_row("kpis"))
        .to have_text "Gezählt über alle Mitmachboxen und die Online-Umfrage dieser Phase."
      expect(switch_row("questions")).to have_text "getrennt nach Mitmachbox und online"
      expect(visibility_form).not_to have_text "Offene Beiträge"
      expect(visibility_form).not_to have_text "Unterstützungen"
      expect(visibility_form).not_to have_text "Abstimmungsfragen"
    end

    it "offers no public switch for the themes of the free texts, which never show publicly" do
      get path

      expect(visibility_form).to have_css("#projekt_phase_evaluation_visibilities_#{phase.id}_show_timeline")
      expect(response.body).not_to include("show_open_answer_themes")
    end

    # The public side has no Mitmachbox AI (KI Part 1, decision 9).
    it "offers no public switch for the findings and the AI questions either" do
      get path

      expect(visibility_form).to have_css("#projekt_phase_evaluation_visibilities_#{phase.id}_show_timeline")
      expect(response.body).not_to include("show_key_findings")
      expect(response.body).not_to include("show_ai_questions")
      expect(visibility_form).not_to have_text "KI-Analyse"
    end

    it "says that admins and managers still see the hidden sections" do
      get path

      expect(response.body).to include("Ausgeblendete Abschnitte sehen nur Admins und Projektmanager")
      expect(response.body).not_to include("niemandem angezeigt")
    end
  end

  describe "the footer of the phase" do
    let(:projekt_page) { projekt.page }
    let(:visibility) do
      ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_timeline: true, show_questions: true,
                                               show_channels: false)
    end

    def load_footer(section = "evaluation")
      get projekt_phase_footer_tab_page_path(projekt_page, phase, section: section, format: :js), xhr: true
    end

    before { visibility }

    it "shows the stored figures of the visible sections to a visitor and never calls the platform" do
      load_footer

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("data-section=\\\"timeline\\\"")
      expect(response.body).to include("data-section=\\\"questions\\\"")
      expect(response.body).not_to include("data-section=\\\"channels\\\"")
      expect(response.body).not_to include("data-section=\\\"kpis\\\"")
      expect(response.body).not_to include("mitmachbox_results_export")
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "shows the key figures to a visitor once they are switched on" do
      visibility.update!(show_kpis: true)

      load_footer

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("data-section=\\\"kpis\\\"")
      expect(response.body).to include("phase-key-metrics-card")
    end

    it "gives a manager the sections with the visibility switches" do
      login_as(admin)

      load_footer

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("footer-evaluation-section-toggle")
      expect(response.body).to include("data-section=\\\"channels\\\"")
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "keeps the overview of the phase and offers the evaluation tab next to it" do
      allow(Mitmachbox::PublicSurveyService).to receive(:call).and_return(nil)

      load_footer("")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("projekt-phase-subnav")
      expect(response.body).to include("section=evaluation")
      expect(response.body).to include(I18n.t("custom.projekt_phases.mitmachbox_phase.public_info").first(30))
    end

    it "does not ask the platform for the survey on the evaluation tab" do
      allow(Mitmachbox::PublicSurveyService).to receive(:call)

      load_footer

      expect(Mitmachbox::PublicSurveyService).not_to have_received(:call)
    end

    it "offers no tab for the AI analysis" do
      login_as(admin)

      load_footer

      expect(response.body).not_to include("ai_evaluation")
    end

    it "offers a visitor no tab and no findings, also with AI and the AI switches on" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      visibility.update!(show_key_findings: true, show_ai_questions: true)
      finding = { "label" => "Zustimmung", "title" => "Hohe Zustimmung zum Platz", "body" => "30 von 40",
                  "sentiment" => "positive", "references" => [] }
      row.update!(data: row.data.merge("key_findings" => [finding]))

      load_footer

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("ai_evaluation")
      expect(response.body).not_to include("Hohe Zustimmung zum Platz")
      expect(response.body).not_to include("data-section=\\\"key_findings\\\"")
    end
  end

  describe "the themes of the free texts" do
    let(:switch_key) { "feature.mitmachbox.ai_open_answers" }
    let(:themes) do
      { "generated_at" => Time.current.iso8601, "tone" => "Sachlich kritisch",
        "questions" => [{ "question_id" => 11, "prompt" => "Was fehlt hier?", "total" => 42, "analysed" => 40,
                          "skipped" => nil,
                          "themes" => [{ "title" => "Mehr Sitzplätze", "summary" => "Bänke im Schatten.", "count" => 18 }] }] }
    end
    let(:finding) do
      { "label" => "Zustimmung", "title" => "Hohe Zustimmung zum Platz", "body" => "30 von 40",
        "sentiment" => "positive", "references" => [] }
    end

    before do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      row.update!(data: row.data.merge("ai_generated_at" => Time.current.iso8601, "key_findings" => [finding],
                                       "open_answer_themes" => themes))
    end

    def switch(value)
      ProjektPhase.find(phase.id).settings.find_by(key: switch_key).update!(value: value)
    end

    describe "on the admin page" do
      let(:path) { evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id) }

      before { login_as(admin) }

      it "heads them like the findings and the AI questions, with and without themes" do
        switch("active")
        get path
        themes = Capybara.string(response.body).find("section[data-section='open_answer_themes']")

        expect(themes).to have_css(".er-section-header .er-section-icon")
        expect(themes.find(".er-section-header .er-section-title")).to have_text "Themen aus Freitexten"
        expect(themes).to have_text "Nur hier und im PDF, nie öffentlich."
        expect(themes).not_to have_css("h2")

        switch("inactive")
        get path
        hint = Capybara.string(response.body).find("section[data-section='open_answer_themes']")

        expect(hint.find(".er-section-header .er-section-title")).to have_text "Themen aus Freitexten"
        expect(hint).not_to have_css("h2")
      end

      it "shows them in the KI tab after the findings with the switch on" do
        switch("active")

        get path
        page = Capybara.string(response.body)

        expect(page.all("custom-tab-panel[for='ai'] > section[data-section]").map { |node| node["data-section"] })
          .to eq %w[key_findings open_answer_themes ai_questions]
        expect(page).to have_css("section[data-section='open_answer_themes'] .insight-title", text: "Mehr Sitzplätze")
        expect(page).to have_css("section[data-section='open_answer_themes'] .phase-tone-pill__value", text: "Sachlich kritisch")
      end

      it "shows only the hint with the switch off" do
        get path
        page = Capybara.string(response.body)

        expect(page).to have_css("custom-tab-panel[for='ai'] > section[data-section='open_answer_themes']",
                                 text: "Die Auswertung der Freitexte ist für diese Phase ausgeschaltet.")
        expect(page).not_to have_text "Mehr Sitzplätze"
        expect(page).not_to have_text "Sachlich kritisch"
      end

      context "with nothing stored yet" do
        let(:empty_note) { "Noch keine Themen. Sie entstehen beim nächsten Klick auf „KI-Analyse neu generieren“." }

        before { row.update!(data: row.data.except("open_answer_themes")) }

        it "says so in the KI tab with the switch on" do
          switch("active")

          get path
          page = Capybara.string(response.body)

          expect(page).to have_css("custom-tab-panel[for='ai'] > section[data-section='open_answer_themes'] .phase-empty-note",
                                   text: empty_note)
          expect(page).not_to have_text "Die Auswertung der Freitexte ist für diese Phase ausgeschaltet."
        end

        it "does not say it with the switch off" do
          get path

          expect(Capybara.string(response.body)).not_to have_text "Noch keine Themen."
        end

        it "does not say it without AI" do
          switch("active")
          allow(Ai::Settings).to receive(:ai_available?).and_return(false)

          get path

          expect(Capybara.string(response.body)).not_to have_text "Noch keine Themen."
        end

        it "does not say it once themes are stored" do
          switch("active")
          row.update!(data: row.data.merge("open_answer_themes" => themes))

          get path

          expect(Capybara.string(response.body)).not_to have_text "Noch keine Themen."
        end
      end

      it "shows nothing new without AI" do
        switch("active")
        allow(Ai::Settings).to receive(:ai_available?).and_return(false)

        get path
        page = Capybara.string(response.body)

        expect(page).not_to have_css("section[data-section='open_answer_themes']")
        expect(page).not_to have_text "Mehr Sitzplätze"
      end
    end

    describe "in the PDF" do
      let(:pdf_html) { [] }

      before do
        login_as(admin)
        html = pdf_html
        allow(Grover).to receive(:new) do |source, **|
          html << source
          instance_double(Grover, to_pdf: "%PDF-1.4")
        end
      end

      def download(sections)
        get evaluation_pdf_adm_projekts_projekt_path(projekt),
            params: { pdf_options: { phase_ids: [phase.id], sections: { phase.id => sections } } }
        Capybara.string(pdf_html.first)
      end

      it "carries the themes when selected, with the switch on" do
        switch("active")

        page = download(%w[kpis open_answer_themes])

        expect(page.all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] })
          .to eq %W[phase:#{phase.id}:kpis phase:#{phase.id}:open_answer_themes]
        expect(page).to have_css(".insight-title", text: "Mehr Sitzplätze")
      end

      it "has no empty-state line with the switch on and nothing stored" do
        switch("active")
        row.update!(data: row.data.except("open_answer_themes"))

        expect(download(%w[kpis open_answer_themes])).not_to have_text "Noch keine Themen."
      end

      it "leaves them out when they are not selected" do
        switch("active")

        expect(download(%w[kpis])).not_to have_text "Mehr Sitzplätze"
      end

      it "leaves them out with the switch off even when selected" do
        page = download(%w[kpis open_answer_themes])

        expect(page).not_to have_text "Mehr Sitzplätze"
        expect(page).not_to have_text "Sachlich kritisch"
      end

      it "offers the section in the PDF options only with the switch on" do
        get evaluation_pdf_options_adm_projekts_projekt_path(projekt)
        expect(response.body).not_to include("pdf_options_section_#{phase.id}_open_answer_themes")

        switch("active")
        get evaluation_pdf_options_adm_projekts_projekt_path(projekt)

        expect(response.body).to include("pdf_options_section_#{phase.id}_open_answer_themes")
        expect(response.body).to include("Themen aus Freitexten")
      end
    end

    describe "in the public footer" do
      let(:projekt_page) { projekt.page }

      before do
        switch("active")
        ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_timeline: true, show_key_findings: true,
                                                 show_open_answer_themes: true)
      end

      def load_footer
        get projekt_phase_footer_tab_page_path(projekt_page, phase, section: "evaluation", format: :js), xhr: true
      end

      it "shows neither themes nor tone to a visitor" do
        load_footer

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("Mehr Sitzpl")
        expect(response.body).not_to include("Sachlich kritisch")
        expect(response.body).not_to include("open_answer_themes")
      end

      it "shows neither themes nor tone to a manager in the footer" do
        login_as(admin)

        load_footer

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("Mehr Sitzpl")
        expect(response.body).not_to include("Sachlich kritisch")
      end
    end
  end
end
