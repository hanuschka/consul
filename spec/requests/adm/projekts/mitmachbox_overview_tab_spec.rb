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

    it "sends an invalid state back to the overview" do
      patch mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase, state: "bogus")

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end

  it "explains every action without a click and says which level it affects" do
    page = tab

    expect(page).to have_text(t_tab("survey_scope_pill"))
    expect(page).to have_text(t_tab("status_row_text"))
    expect(page).to have_text(t_tab("archive_row_text"))
  end

  it "leaves the questions and publishing to the questions tab" do
    page = tab

    expect(page).not_to have_text(I18n.t("adm.projekts.phases.mitmachbox_questions.publish_bar_text"))
    expect(page).not_to have_css("form[action='#{mitmachbox_publish_draft_adm_projekts_phase_path(projekt_phase)}']")
  end

  it "separates archiving from closing and says it cannot be undone" do
    page = tab

    expect(page).to have_text(t_tab("end_section_title"))
    expect(page).to have_text(t_tab("end_scope_pill"))
    expect(page).to have_css("button", text: t_tab("close_button"))
    expect(page).to have_css("button", text: t_tab("archive_button"))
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
      expect(page).to have_link(t_overview("schedule_change"), href: duration_adm_projekts_phase_path(projekt_phase))
    end

    context "with run dates" do
      let(:survey_extras) { { "starts_on" => "2026-12-01", "ends_on" => "2026-12-31" } }

      it "shows both dates and links to the duration tab" do
        page = tab

        expect(page).to have_text("01.12.2026 – 31.12.2026")
        expect(page).to have_link(t_overview("schedule_change"), href: duration_adm_projekts_phase_path(projekt_phase))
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

    it "shows the archived status and no further archive action" do
      page = tab

      expect(page).to have_text(t_tab("status_badges.archived"))
      expect(page).not_to have_css("button", text: t_tab("archive_button"))
      expect(page).not_to have_text(t_tab("end_section_title"))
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
