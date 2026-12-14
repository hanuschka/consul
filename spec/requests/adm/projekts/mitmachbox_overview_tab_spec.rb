require "rails_helper"

describe "Adm Mitmachbox overview tab", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:current_version) { { "id" => 29, "version_number" => 3 } }
  let(:draft_version) { { "id" => 30, "version_number" => 4 } }
  let(:state) { "open" }
  let(:survey_extras) { {} }
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => state, "responses_count" => 29,
      "draft_version" => draft_version, "current_version" => current_version,
      "current_version_id" => current_version&.fetch("id") }.merge(survey_extras)
  end
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:versions) { instance_double(Mitmachbox::Resources::Versions) }
  let(:preview_links) do
    instance_double(Mitmachbox::Resources::PreviewLinks, find: { "url" => "https://app.mitmachboxen.de/p/abc" })
  end
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: versions, preview_links: preview_links) }
  let(:configured) { true }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def tab
    get mitmachbox_overview_adm_projekts_phase_path(projekt_phase)
    Capybara.string(response.body)
  end

  def t_tab(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_survey.#{key}", **options)
  end

  def t_overview(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_overview.#{key}", **options)
  end

  def platform_error(code, klass: Mitmachbox::ValidationError)
    klass.new(api_code: code, api_message: "platform text", http_status: 422)
  end

  describe "phase tabs" do
    let(:actions) do
      %w[mitmachbox_overview mitmachbox_settings duration naming mitmachbox_questions mitmachbox_deployments mitmachbox_results]
    end
    let(:tab_labels) { actions.map { |action| I18n.t("adm.projekts.phases.projekt_phase.#{action}") } }

    it "names the Mitmachbox tabs Überblick, Einstellungen, Fragen, Boxen & Zeitplan and Ergebnisse" do
      german = (actions - %w[duration naming]).map { |action| I18n.t("adm.projekts.phases.projekt_phase.#{action}", locale: :de) }

      expect(german).to eq ["Überblick", "Einstellungen", "Fragen", "Boxen & Zeitplan", "Ergebnisse"]
    end

    it "opens the phase on the Überblick tab" do
      expect(projekt_phase.admin_nav_bar_items.first).to eq "mitmachbox_overview"
    end

    it "orders every tab of the phase" do
      expect(projekt_phase.admin_nav_bar_items).to eq %w[
        mitmachbox_overview mitmachbox_settings duration naming mitmachbox_questions
        mitmachbox_deployments mitmachbox_tafel mitmachbox_results evaluation
      ]
    end

    it "shows those tabs in that order" do
      page = tab
      labels = page.all("a").map { |node| node.text.strip }.select { |text| text.in?(tab_labels) }

      expect(labels).to eq tab_labels
    end

    it "does not offer the general settings nor the old survey tab" do
      page = tab

      expect(page).not_to have_link(href: general_settings_adm_projekts_phase_path(projekt_phase))
      expect(page).not_to have_link(href: mitmachbox_survey_adm_projekts_phase_path(projekt_phase))
    end

    it "links every tab to its own page" do
      page = tab

      actions.each do |action|
        expect(page).to have_link(href: send("#{action}_adm_projekts_phase_path", projekt_phase))
      end
    end
  end

  describe "hint and the general phase tabs" do
    it "says in the hint what the overview does and that the other parts have tabs of their own" do
      expect(tab).to have_css(".adm-hint__text", text: t_overview(:hint_text))
      expect(t_overview(:hint_text, locale: :de))
        .to eq "Hier öffnen und schließen Sie die Umfrage, sehen ihre Laufzeit, starten eine neue Runde " \
               "und archivieren sie. Einstellungen, Fragen, Boxen, Tafel und Ergebnisse haben je einen " \
               "eigenen Tab."
    end

    it "says on the duration tab that the dates open and close the survey on the boxes and online" do
      get duration_adm_projekts_phase_path(projekt_phase)

      page = Capybara.string(response.body)

      expect(page).to have_text(I18n.t("adm.projekts.phases.duration.dates_description_mitmachbox"))
      expect(page).not_to have_text(I18n.t("adm.projekts.phases.duration.dates_description"))
      expect(I18n.t("adm.projekts.phases.duration.dates_description_mitmachbox", locale: :de))
        .to include("Zu diesen Terminen öffnet und schließt sie sich von selbst")
    end

    it "names the duration and naming tabs in the browser title" do
      get duration_adm_projekts_phase_path(projekt_phase)
      expect(Capybara.string(response.body).title)
        .to include("#{projekt_phase.title} | #{I18n.t("adm.projekts.phases.duration.title")}")

      get naming_adm_projekts_phase_path(projekt_phase)
      expect(Capybara.string(response.body).title)
        .to include("#{projekt_phase.title} | #{I18n.t("adm.projekts.phases.naming.title")}")
    end
  end

  describe "old survey tab links" do
    it "redirect permanently to the overview" do
      get mitmachbox_survey_adm_projekts_phase_path(projekt_phase)

      expect(response).to have_http_status(:moved_permanently)
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end

  describe "redirects after an action" do
    before { allow(Mitmachbox::PublicSurveyService).to receive(:expire!) }

    it "sends a state change back to the overview" do
      allow(surveys).to receive(:update_state)

      patch mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "closed")

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    it "sends survey creation back to the overview" do
      allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call)

      post mitmachbox_create_survey_adm_projekts_phase_path(projekt_phase)

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    it "sends a published draft to the questions tab" do
      allow(versions).to receive(:publish)

      post mitmachbox_publish_draft_adm_projekts_phase_path(projekt_phase)

      expect(response).to redirect_to(mitmachbox_questions_adm_projekts_phase_path(projekt_phase))
    end

    it "sends archiving back to the overview" do
      allow(surveys).to receive(:update_state)

      patch mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "archived")

      expect(surveys).to have_received(:update_state).with(projekt_phase.mitmachbox_survey_id, "archived")
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    it "sends a failed archiving back to the overview too" do
      allow(surveys).to receive(:update_state).and_raise(platform_error("project_archived"))

      patch mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "archived")

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    it "sends an invalid state back to the overview" do
      patch mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "bogus")

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end

  describe "the survey card" do
    def t_rounds(key, **options)
      I18n.t("adm.projekts.phases.mitmachbox_rounds.#{key}", **options)
    end

    it "has no heading and shows the status and the answer count in one badge in the status row" do
      page = tab

      expect(page).not_to have_css("h2", text: t_tab("survey_section_title"))
      expect(page).to have_css("[data-mitmachbox-status] .kern-badge",
                               text: "#{t_tab("status_badges.open")} · #{t_tab("responses_count", count: 29)}")
      expect(page).to have_css(".kern-badge", text: "#{t_tab("status_badges.open")} · #{t_tab("responses_count", count: 29)}")
    end

    context "with one answer" do
      let(:survey_extras) { { "responses_count" => 1 } }

      it "counts it in the singular" do
        expect(tab).to have_css(".kern-badge", text: "#{t_tab("status_badges.open")} · #{t_tab("responses_count", count: 1)}")
        expect(t_tab("responses_count", count: 1)).to eq "1 response"
      end
    end

    context "with answers on earlier versions of the questions" do
      let(:survey_extras) { { "responses_count" => 6, "current_version_responses_count" => 1 } }

      it "names the answers on the current questions next to all answers" do
        badge = "#{t_tab("status_badges.open")} · #{t_tab("responses_count", count: 6)}" \
                "#{t_tab("responses_current", count: 1)}"

        expect(tab).to have_css("[data-mitmachbox-status] .kern-badge", text: badge)
      end
    end

    context "with all answers on the current questions" do
      let(:survey_extras) { { "responses_count" => 6, "current_version_responses_count" => 6 } }

      it "names the count once" do
        expect(tab).to have_css("[data-mitmachbox-status] .kern-badge",
                                text: t_tab("responses_count", count: 6))
        expect(tab).not_to have_text(t_tab("responses_current", count: 6))
      end
    end

    it "says in German how many answers are on the current questions" do
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.responses_current", count: 1, locale: :de))
        .to eq ", davon 1 auf die aktuellen Fragen"
    end

    it "counts German answers in singular and plural" do
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.responses_count", count: 1, locale: :de)).to eq "1 Antwort"
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.responses_count", count: 2, locale: :de)).to eq "2 Antworten"
    end

    it "shows status, Laufzeit, Vorschau, Runden and Archivieren as rows with the explanation left and the button right" do
      page = tab

      expect(page.all(".kern-title--small.mb-3").map(&:text)).to eq [
        t_tab("status_row_title"), t_overview("schedule_row_title"),
        t_overview("preview_title"), t_rounds("title"), t_tab("archive_row_title")
      ]
      expect(page).to have_css(".kern-row .kern-col-md-10 hr.kern-divider")
      expect(page).to have_text(t_overview("schedule_row_text"))
      expect(page).to have_text(t_overview("preview_text"))
      expect(page).to have_text(t_rounds("intro"))
      expect(page.find("[data-mitmachbox-rounds]").text.squish).to eq t_rounds("round", n: 1)
      expect(page).to have_css("a.kern-btn--secondary[href='#{duration_adm_projekts_phase_path(projekt_phase)}']",
                               text: t_overview("schedule_change"))
    end

    it "has exactly one primary button, the one that closes the survey" do
      page = tab

      expect(page).to have_css(".kern-btn--primary", count: 1)
      expect(page).to have_css("button.kern-btn--primary", text: t_tab("close_button"))
      expect(page).to have_css("a.kern-btn--secondary", text: t_overview("preview_button"))
      expect(page).to have_css("button.kern-btn--secondary", text: t_rounds("start"))
    end

    it "says next to the close button that it takes effect on all devices and keeps the answers" do
      page = tab

      expect(page).to have_text(t_tab("status_row_text"))
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.status_row_text", locale: :de))
        .to eq "Öffnen und Schließen gilt sofort für alle Mitmachbox-Geräte und die Online-Umfrage auf der Projektseite. " \
               "Beim Schließen bleiben die gesammelten Antworten erhalten, die Umfrage lässt sich später wieder öffnen."
    end

    it "shows no pills and none of the removed explanation paragraphs" do
      page = tab

      expect(page).not_to have_css(".kern-badge--small")
      expect(page).not_to have_css(".kern-card")
      %w[survey_scope_pill survey_scope_note].each do |key|
        expect(I18n).not_to exist("adm.projekts.phases.mitmachbox_survey.#{key}", :de)
      end
    end

    it "carries the explanations in the confirm texts of the buttons" do
      page = tab
      close = page.find("form[action='#{mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "closed")}']")
      start = page.find("form[action='#{mitmachbox_start_round_adm_projekts_phase_path(projekt_phase)}']")

      expect(close["data-turbo-confirm"]).to eq t_tab("close_confirm")
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.close_confirm", locale: :de)).to include("Bereits gesammelte Antworten bleiben erhalten")
      expect(start["data-turbo-confirm"]).to eq t_rounds("start_confirm", n: 2)
      expect(I18n.t("adm.projekts.phases.mitmachbox_rounds.start_confirm", n: 2, locale: :de))
        .to include("Antworten, Boxen und Laufzeit werden nicht übernommen")
    end

    it "offers archiving as the last row, with the confirm text and a danger-secondary button, without card or header" do
      page = tab
      archive_path = mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "archived")
      form = page.find("form[action='#{archive_path}']")

      expect(page).to have_text(t_tab("archive_row_text"))
      expect(form).to have_css("button.kern-btn--danger.kern-btn--secondary", text: t_tab("archive_button"))
      expect(form["data-turbo-confirm"]).to eq t_tab("archive_confirm")
      expect(page).not_to have_css(".kern-badge--danger")
      expect(page.all(".kern-title--small.mb-3").last.text).to eq t_tab("archive_row_title")
    end
  end

  it "leaves the questions and publishing to the questions tab" do
    page = tab

    expect(page).not_to have_text(I18n.t("adm.projekts.phases.mitmachbox_questions.publish_bar_text"))
    expect(page).not_to have_css("form[action='#{mitmachbox_publish_draft_adm_projekts_phase_path(projekt_phase)}']")
  end

  it "leaves the settings to the settings tab" do
    page = tab
    online_label = I18n.t("projekt_phase_setting.mitmachbox_phase.feature.general.answer_survey_online")

    expect(page).not_to have_text(online_label)
    expect(page).not_to have_text(t_overview("box_participation_title"))
    expect(page).not_to have_text(t_overview("protection_title"))
    expect(page).not_to have_css("form[action='#{mitmachbox_box_participation_adm_projekts_phase_path(projekt_phase)}']")
    expect(page).not_to have_css("form[action='#{mitmachbox_protection_adm_projekts_phase_path(projekt_phase)}']")
  end

  %w[confirmation codes].each do |level|
    context "with the protection on #{level}" do
      let(:survey_extras) { { "project" => { "id" => 3, "duplicate_protection" => level } } }

      it "shows neither the confirmation level nor the access codes" do
        page = tab

        expect(page).not_to have_text(t_overview("confirmation_title"))
        expect(page).not_to have_text(t_overview("codes_title"))
      end
    end
  end

  describe "preview link" do
    it "stays on the overview and opens in a new tab" do
      expect(tab).to have_css("a[href='#{mitmachbox_preview_adm_projekts_phase_path(projekt_phase)}'][target='_blank']",
                              text: t_overview("preview_button"))
    end

    it "redirects to the url the platform returns" do
      get mitmachbox_preview_adm_projekts_phase_path(projekt_phase)

      expect(preview_links).to have_received(:find).with(projekt_phase.mitmachbox_survey_id)
      expect(response).to redirect_to("https://app.mitmachboxen.de/p/abc")
    end

    it "does not follow a url that is not http(s)" do
      allow(preview_links).to receive(:find).and_return({ "url" => "javascript:alert(1)" })

      get mitmachbox_preview_adm_projekts_phase_path(projekt_phase)

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    it "shows a platform error on the overview" do
      allow(preview_links).to receive(:find).and_raise(platform_error("foreign_project", klass: Mitmachbox::ForbiddenError))

      get mitmachbox_preview_adm_projekts_phase_path(projekt_phase)

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.foreign_project")
    end
  end

  describe "schedule row" do
    it "says the duration is not set while the survey has no run dates" do
      page = tab

      expect(page).to have_text(t_overview("schedule_row_title"))
      expect(page).to have_text(t_overview("schedule_not_set"))
      expect(page).to have_css("a[href='#{duration_adm_projekts_phase_path(projekt_phase)}']", text: t_overview("schedule_change"))
    end

    context "with run dates" do
      let(:survey_extras) { { "starts_on" => "2026-12-01", "ends_on" => "2026-12-31" } }

      it "shows both dates and links to the duration tab" do
        page = tab

        expect(page).to have_text("01.12.2026 – 31.12.2026")
        expect(page).to have_css("a[href='#{duration_adm_projekts_phase_path(projekt_phase)}']", text: t_overview("schedule_change"))
      end
    end

    context "with a start date only" do
      let(:survey_extras) { { "starts_on" => "2026-12-01", "ends_on" => nil } }

      it "shows the open end" do
        expect(tab).to have_text(t_overview("schedule_from", date: "01.12.2026"))
      end
    end
  end

  context "when the survey is planned" do
    let(:state) { "draft" }
    let(:survey_extras) { { "planned" => true, "starts_on" => "2026-12-01" } }

    it "shows the planned badge with the start date and no open button" do
      page = tab

      expect(page).to have_text(t_overview("planned_badge", date: "01.12.2026"))
      expect(page).to have_css(".kern-badge", text: t_tab("responses_count", count: 29))
      expect(page).not_to have_css("button", text: t_tab("open_button"))
      expect(page).not_to have_css("button", text: t_tab("reopen_button"))
    end
  end

  context "when the survey is closed" do
    let(:state) { "closed" }

    it "offers to reopen with an icon other than the test run's" do
      page = tab
      reopen_icon = page.find("button", text: t_tab("reopen_button")).find(".material-symbols-outlined").text

      expect(page).to have_text(t_tab("status_badges.closed"))
      expect(page).to have_css("button.kern-btn--primary", text: t_tab("reopen_button"), count: 1)
      expect(page).to have_css(".kern-btn--primary", count: 1)
      expect(reopen_icon).not_to eq "visibility"
    end

    context "without a published version" do
      let(:current_version) { nil }

      it "disables reopening and explains why" do
        page = tab

        expect(page).to have_css("button[disabled]", text: t_tab("reopen_button"))
        expect(page).to have_text(t_tab("open_requires_published_hint"))
      end
    end
  end

  context "before the first version is published" do
    let(:state) { "draft" }
    let(:current_version) { nil }

    it "shows the survey as not yet opened and explains why it cannot be opened" do
      page = tab

      expect(page).to have_text(t_tab("status_badges.draft"))
      expect(page).to have_css("button[disabled]", text: t_tab("open_button"))
      expect(page).to have_text(t_tab("open_requires_published_hint"))
    end
  end

  context "when the survey is archived" do
    let(:state) { "archived" }

    it "shows the archived status with no action that changes the state" do
      page = tab

      expect(page).to have_css(".kern-badge", text: t_tab("status_badges.archived"))
      expect(page).not_to have_css(".kern-btn--primary")
      expect(page).not_to have_css("button", text: t_tab("archive_button"))
      expect(page).not_to have_text(t_tab("archive_row_text"))
    end
  end

  context "when Mitmachbox is not configured" do
    let(:configured) { false }

    it "shows the unconfigured state" do
      expect(tab).to have_text(t_tab("unconfigured_title"))
    end

    it "points the boxes tab back to the overview with one line and a link" do
      get mitmachbox_deployments_adm_projekts_phase_path(projekt_phase)
      page = Capybara.string(response.body)

      expect(page).to have_text(t_overview("setup_first"))
      expect(page).to have_link(href: mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
      expect(page).not_to have_text(t_tab("unconfigured_title"))
    end

    it "points the results tab back to the overview with one line and a link" do
      get mitmachbox_results_adm_projekts_phase_path(projekt_phase)
      page = Capybara.string(response.body)

      expect(page).to have_text(t_overview("setup_first"))
      expect(page).to have_link(href: mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end

  context "when the phase has no survey yet" do
    let(:projekt_phase) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }

    it "offers to create the survey" do
      expect(tab).to have_text(t_tab("missing_title"))
    end

    it "points the boxes tab back to the overview" do
      get mitmachbox_deployments_adm_projekts_phase_path(projekt_phase)

      expect(response.body).to include(t_overview("setup_first"))
    end
  end

  context "when the survey no longer exists on the platform" do
    before { allow(surveys).to receive(:find).and_raise(Mitmachbox::NotFoundError) }

    it "offers a new survey" do
      expect(tab).to have_text(t_tab("lost_title"))
    end
  end
end
