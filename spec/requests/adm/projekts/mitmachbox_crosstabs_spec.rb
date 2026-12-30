require "rails_helper"
require "mitmachbox/error"

# The preview and the pinning of cross tabs in the evaluation of a Mitmachbox
# phase. The platform keeps the pinned list; Consul reads it right before
# every change and sends the whole new list with the one pair added or removed.
describe "Mitmachbox cross tabs of a phase", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:survey_id) { phase.mitmachbox_survey_id }

  let(:phase_tab) { evaluation_adm_projekts_phase_path(phase) }
  let(:project_page) { evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id) }
  let(:preview_path) { mitmachbox_crosstab_adm_projekts_phase_path(phase) }
  let(:pins_path) { mitmachbox_crosstab_pins_adm_projekts_phase_path(phase) }
  let(:frame_id) { "mitmachbox-crosstab-preview-#{phase.id}" }

  let(:table) do
    { "question" => "q-1", "by" => "channel", "question_id" => 11, "question_prompt" => "Wie gefällt Ihnen der Platz?",
      "multiple_choice" => false, "by_label" => "Erhebungsort",
      "options" => [{ "id" => 111, "label" => "Gut" }, { "id" => 112, "label" => "Schlecht" }],
      "rows" => [{ "key" => "web", "label" => "Online", "n" => 20, "counts" => [16, 4] }],
      "highlight" => nil }
  end

  let(:existing) { { "question" => "q-2", "by" => "q-3" } }
  let(:new_pair) { { "question" => "q-1", "by" => "channel" } }
  let(:max_pinned) { 12 }
  # What the platform reports now: the tables it computes and its limit.
  let(:platform_report) do
    { "crosstabs" => [existing], "crosstabs_removed" => 0,
      "settings" => { "pinned_crosstabs" => [existing], "max_pinned" => max_pinned } }
  end

  let(:reports_resource) do
    instance_double(Mitmachbox::Resources::Reports,
                    find: platform_report, crosstab: table, pin_crosstabs: { "crosstabs" => [] })
  end
  let(:client) { instance_double(Mitmachbox::Client, reports: reports_resource) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:refresh_regular_stats)
    login_as(admin)
  end

  def t_cross(key, **options)
    I18n.t("adm.projekts.projekts.evaluation.mitmachbox.crosstabs.#{key}", locale: :de, **options)
  end

  def create_row(max_pinned: 12)
    evaluation = projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, generated_at: Time.current,
      data: { "phase_id" => phase.id, "phase_type" => "ProjektPhase::MitmachboxPhase",
              "stats" => { "report" => { "max_pinned" => max_pinned } } }
    )
  end

  describe "on the admin pages of the phase" do
    let(:live_question) do
      { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
        "required" => true, "answered" => 40, "reached" => 40, "open_answer_count" => 0,
        "options" => [{ "id" => 111, "position" => 1, "label" => "Gut", "open_answer" => false, "count" => 40,
                       "count_by_source" => { "device" => 40, "web" => 0 } }] }
    end
    let(:live_results) do
      { "version" => { "id" => 5, "version_number" => 2, "languages" => [] }, "responses_total" => 40,
        "responses_total_by_source" => { "device" => 40, "web" => 0 },
        "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 13 + [40] },
        "hourly" => [], "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 40 }],
        "languages" => [{ "language" => "de", "count" => 40 }], "questions" => [live_question] }
    end
    let(:live_report) do
      { "hourly" => { "channels" => [] }, "crosstabs" => [table], "crosstabs_removed" => 1,
        "settings" => { "pinned_crosstabs" => [{ "question" => "q-1", "by" => "channel" }], "max_pinned" => 12 },
        "questions" => [{ "id" => 11, "lineage_key" => "q-1", "demographic" => false }] }
    end
    let(:results_resource) { instance_double(Mitmachbox::Resources::Results, find: live_results) }
    let(:client) do
      instance_double(Mitmachbox::Client, results: results_resource, reports: reports_resource)
    end

    before do
      allow(reports_resource).to receive(:find).and_return(live_report)
      create_row
    end

    [:phase_tab, :project_page].each do |page_name|
      it "shows the live tables with the picker and sends the page it is on as return_to (#{page_name})" do
        path = public_send(page_name)

        get path

        expect(response).to have_http_status(:ok)
        page = Capybara.string(response.body)
        block = page.find("section[data-section='crosstabs']")
        expect(block).to have_css("h4", text: "Wie gefällt Ihnen der Platz? nach Erhebungsort")
        expect(block).to have_text "1 angeheftete Kreuztabelle passt nicht mehr"
        expect(block).to have_css("turbo-frame#mitmachbox-crosstab-preview-#{phase.id}")
        unpin = block.find("form[action='#{pins_path}']")
        expect(unpin).to have_button t_cross("unpin")
        expect(unpin.find("input[name='return_to']", visible: :all)["value"]).to eq URI(path).path
      end
    end

    it "gives the question and the feature the same width, each select filling its field" do
      get phase_tab
      fields = Capybara.string(response.body).all("form.mmb-crosstab-picker .mmb-crosstab-picker__field")

      expect(fields.size).to eq 2
      expect(fields.map { |field| field[:style] }.uniq).to eq ["width: 20rem; max-width: 100%;"]
      fields.each { |field| expect(field).to have_css(".kern-form-input__select-wrapper.w-100 select.w-100") }
    end
  end

  describe "the preview" do
    let(:params) { { question: "q-1", by: "channel", return_to: project_page } }

    it "asks the platform for the pair and shows the table without storing anything" do
      row = create_row

      expect { get preview_path, params: params }.not_to change { [ProjektPhaseEvaluation.count, row.reload.data] }

      expect(response).to have_http_status(:ok)
      expect(reports_resource).to have_received(:crosstab).with(survey_id, question: "q-1", by: "channel")
      expect(reports_resource).not_to have_received(:pin_crosstabs)
      page = Capybara.string(response.body)
      expect(page).to have_css("turbo-frame##{frame_id}")
      expect(page).to have_css("h4", text: "Wie gefällt Ihnen der Platz? nach Erhebungsort")
      expect(page).to have_css("td", text: "80 %")
    end

    it "offers the button to pin, sending only the pair and the page to return to" do
      get preview_path, params: params
      form = Capybara.string(response.body).find("turbo-frame##{frame_id} form[action='#{pins_path}']")

      expect(form).to have_button t_cross("pin")
      expect(form["data-turbo-frame"]).to eq "_top"
      expect(form.find("input[name='question']", visible: :all)["value"]).to eq "q-1"
      expect(form.find("input[name='by']", visible: :all)["value"]).to eq "channel"
      expect(form.find("input[name='return_to']", visible: :all)["value"]).to eq project_page
      expect(form).not_to have_css("input[name^='pins']", visible: :all)
      expect(reports_resource).to have_received(:find).with(survey_id)
    end

    it "offers no second pin for a table that the platform has pinned already" do
      allow(reports_resource).to receive(:find).and_return(platform_report.merge("crosstabs" => [new_pair]))

      get preview_path, params: params

      expect(Capybara.string(response.body)).not_to have_button t_cross("pin")
    end

    context "when the platform's limit of pinned tables is reached" do
      let(:max_pinned) { 1 }

      it "shows the hint of the limit instead of the button" do
        get preview_path, params: params

        page = Capybara.string(response.body)
        expect(page).not_to have_button t_cross("pin")
        expect(page).to have_css("turbo-frame##{frame_id}", text: t_cross("max_hint", max: 1))
        expect(page).to have_css("h4", text: "Wie gefällt Ihnen der Platz? nach Erhebungsort")
      end
    end

    it "shows the error text inside the frame when the platform cannot say what is pinned" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError)

      get preview_path, params: params

      expect(response).to have_http_status(:ok)
      page = Capybara.string(response.body)
      expect(page).to have_css("turbo-frame##{frame_id}", text: I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de))
      expect(page).not_to have_button t_cross("pin")
    end

    it "never takes a return_to from another place into the form" do
      get preview_path, params: params.merge(return_to: "https://evil.example/x")
      form = Capybara.string(response.body).find("form[action='#{pins_path}']")

      expect(form.find("input[name='return_to']", visible: :all)["value"]).to eq phase_tab
    end

    it "escapes the texts of the platform" do
      allow(reports_resource).to receive(:crosstab).and_return(
        table.merge("question_prompt" => "<script>alert(1)</script>", "by_label" => "<b>x</b>",
                    "rows" => [{ "key" => "k", "label" => "<img src=x>", "n" => 20, "counts" => [1, 1] }])
      )

      get preview_path, params: params

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).not_to include("<img src=x>")
      expect(response.body).to include("&lt;img src=x&gt;")
    end

    it "shows the sentence of an invalid pair inside the frame" do
      allow(reports_resource).to receive(:crosstab).and_raise(
        Mitmachbox::ValidationError.new(http_status: 422, api_code: "invalid_crosstab")
      )

      get preview_path, params: params

      expect(response).to have_http_status(:ok)
      page = Capybara.string(response.body)
      expect(page).to have_css("turbo-frame##{frame_id}", text: t_cross("invalid"))
      expect(page).not_to have_button t_cross("pin")
    end

    it "shows the error text of a platform that is down inside the frame" do
      allow(reports_resource).to receive(:crosstab).and_raise(Mitmachbox::ConnectionError)

      get preview_path, params: params

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_css(
        "turbo-frame##{frame_id}", text: I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
      )
    end

    it "does not ask the platform without a question and a feature" do
      get preview_path, params: { question: "q-1", return_to: phase_tab }

      expect(response).to have_http_status(:ok)
      expect(reports_resource).not_to have_received(:crosstab)
      expect(Capybara.string(response.body)).to have_text t_cross("invalid")
    end

    it "sends a phase without a survey to the overview" do
      phase.update_column(:mitmachbox_survey_id, nil)

      get preview_path, params: params

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(phase))
      expect(reports_resource).not_to have_received(:crosstab)
    end
  end

  describe "pinning" do
    def pin(pair = new_pair, **extra)
      patch pins_path, params: { return_to: project_page }.merge(pair).merge(extra)
    end

    it "reads the list of the platform, adds the pair, goes back to the page it came from and says so" do
      pin

      expect(reports_resource).to have_received(:find).with(survey_id).ordered
      expect(reports_resource).to have_received(:pin_crosstabs).with(
        survey_id, [{ question: "q-2", by: "q-3" }, { question: "q-1", by: "channel" }]
      ).ordered
      expect(response).to redirect_to(project_page)
      expect(flash[:notice]).to eq t_cross("pinned")
    end

    it "does not double a pair that is pinned already" do
      pin(existing)

      expect(reports_resource).to have_received(:pin_crosstabs).with(survey_id, [{ question: "q-2", by: "q-3" }])
    end

    it "takes the list from the platform, not from the form" do
      pin(new_pair, pins: [{ question: "stale", by: "channel" }])

      expect(reports_resource).to have_received(:pin_crosstabs).with(
        survey_id, [{ question: "q-2", by: "q-3" }, { question: "q-1", by: "channel" }]
      )
    end

    it "leaves out a pinned pair the platform no longer computes" do
      allow(reports_resource).to receive(:find).and_return(
        platform_report.merge("crosstabs" => [existing],
                              "settings" => { "pinned_crosstabs" => [existing, { "question" => "gone", "by" => "channel" }],
                                              "max_pinned" => 12 })
      )

      pin

      expect(reports_resource).to have_received(:pin_crosstabs).with(
        survey_id, [{ question: "q-2", by: "q-3" }, { question: "q-1", by: "channel" }]
      )
    end

    it "falls back to the tab of the phase for a foreign return_to" do
      ["https://evil.example", "//evil.example/x", "/adm/projekts/projekts", "#{phase_tab}?x=1", "#{phase_tab}/../x",
       "#{project_page}/", ""].each do |target|
        patch pins_path, params: new_pair.merge(return_to: target)

        expect(response).to redirect_to(phase_tab)
      end
    end

    it "falls back to the tab of the phase without a return_to and for a return_to that is no string" do
      patch pins_path, params: new_pair
      expect(response).to redirect_to(phase_tab)

      patch pins_path, params: new_pair.merge(return_to: { host: "evil.example" })
      expect(response).to redirect_to(phase_tab)
    end

    it "accepts the project page and the phase tab as return_to" do
      patch pins_path, params: new_pair.merge(return_to: phase_tab)
      expect(response).to redirect_to(phase_tab)

      patch pins_path, params: new_pair.merge(return_to: project_page)
      expect(response).to redirect_to(project_page)
    end

    it "refreshes the stored statistics of the phase" do
      row = create_row

      pin

      expect(ProjektEvaluations::GeneratePhaseEvaluation).to have_received(:refresh_regular_stats).with(row)
    end

    it "does not touch a row that is being generated, and works without a row" do
      pin
      expect(ProjektEvaluations::GeneratePhaseEvaluation).not_to have_received(:refresh_regular_stats)

      create_row.update!(status: :processing)
      pin
      expect(ProjektEvaluations::GeneratePhaseEvaluation).not_to have_received(:refresh_regular_stats)
      expect(flash[:notice]).to eq t_cross("pinned")
    end

    it "keeps the flash when the refresh fails and logs only the class" do
      create_row
      allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:refresh_regular_stats)
        .and_raise(StandardError, "Geheimnis der Plattform")
      allow(Rails.logger).to receive(:warn)

      pin

      expect(response).to redirect_to(project_page)
      expect(flash[:notice]).to eq t_cross("pinned")
      expect(Rails.logger).to have_received(:warn).with(a_string_including("StandardError"))
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including("Geheimnis"))
    end

    it "answers the 422 invalid_crosstab with its sentence" do
      allow(reports_resource).to receive(:pin_crosstabs).and_raise(
        Mitmachbox::ValidationError.new(http_status: 422, api_code: "invalid_crosstab", api_message: "English text")
      )

      pin

      expect(response).to redirect_to(project_page)
      expect(flash[:alert]).to eq t_cross("invalid")
      expect(ProjektEvaluations::GeneratePhaseEvaluation).not_to have_received(:refresh_regular_stats)
    end

    it "answers the 422 too_many_pinned_crosstabs with the limit the platform reported" do
      allow(reports_resource).to receive(:pin_crosstabs).and_raise(
        Mitmachbox::ValidationError.new(http_status: 422, api_code: "too_many_pinned_crosstabs")
      )

      pin

      expect(flash[:alert]).to eq t_cross("too_many", max: 12)
    end

    it "answers too_many_pinned_crosstabs with the general text when the platform reported no limit" do
      allow(reports_resource).to receive(:find).and_return(platform_report.merge("settings" => {}))
      allow(reports_resource).to receive(:pin_crosstabs).and_raise(
        Mitmachbox::ValidationError.new(http_status: 422, api_code: "too_many_pinned_crosstabs", api_message: "Zu viele")
      )

      pin

      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.validation", locale: :de, message: "Zu viele")
    end

    it "answers another failure of the PUT with the general text of the error" do
      allow(reports_resource).to receive(:pin_crosstabs).and_raise(Mitmachbox::ConnectionError)

      pin

      expect(response).to redirect_to(project_page)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
    end

    it "flashes the general error, sends no list and logs only the class when the platform's list cannot be read" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError, "geheime Antwort")
      allow(Rails.logger).to receive(:warn)

      pin

      expect(response).to redirect_to(project_page)
      expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.connection", locale: :de)
      expect(reports_resource).not_to have_received(:pin_crosstabs)
      expect(Rails.logger).to have_received(:warn).with(a_string_including("Mitmachbox::ConnectionError"))
      expect(Rails.logger).not_to have_received(:warn).with(a_string_including("geheime"))
    end

    it "does not replace the list when the platform answers with no report" do
      allow(reports_resource).to receive(:find).and_return(nil)

      pin

      expect(response).to redirect_to(project_page)
      expect(flash[:alert]).to be_present
      expect(reports_resource).not_to have_received(:pin_crosstabs)
    end

    it "refuses a request without a complete pair before any call" do
      patch pins_path, params: { question: "q-1", return_to: project_page }
      expect(response).to have_http_status(:bad_request)

      patch pins_path, params: { by: "channel", return_to: project_page }
      expect(response).to have_http_status(:bad_request)

      patch pins_path, params: { question: { a: "b" }, by: "channel", return_to: project_page }
      expect(response).to have_http_status(:bad_request)

      patch pins_path, params: { question: "q" * 201, by: "channel", return_to: project_page }
      expect(response).to have_http_status(:bad_request)

      expect(reports_resource).not_to have_received(:find)
      expect(reports_resource).not_to have_received(:pin_crosstabs)
    end

    it "sends a phase without a survey to the overview" do
      phase.update_column(:mitmachbox_survey_id, nil)

      pin

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(phase))
      expect(reports_resource).not_to have_received(:pin_crosstabs)
    end

    it "sends a phase that is no Mitmachbox phase away instead of failing" do
      voting = create(:projekt_phase, projekt: projekt, type: "ProjektPhase::VotingPhase", active: true)

      patch mitmachbox_crosstab_pins_adm_projekts_phase_path(voting), params: new_pair.merge(return_to: project_page)
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(voting))

      get mitmachbox_crosstab_adm_projekts_phase_path(voting), params: { question: "q-1", by: "channel" }
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(voting))

      expect(reports_resource).not_to have_received(:pin_crosstabs)
      expect(reports_resource).not_to have_received(:crosstab)
    end
  end

  describe "removing a pin" do
    let(:platform_report) do
      { "crosstabs" => [existing, new_pair], "settings" => { "pinned_crosstabs" => [existing, new_pair], "max_pinned" => 12 } }
    end

    it "sends the platform's list without the pair and says the table is removed" do
      patch pins_path, params: existing.merge(unpin: "1", return_to: project_page)

      expect(reports_resource).to have_received(:pin_crosstabs).with(survey_id, [{ question: "q-1", by: "channel" }])
      expect(response).to redirect_to(project_page)
      expect(flash[:notice]).to eq t_cross("unpinned")
    end

    it "sends an empty list when the last table goes" do
      allow(reports_resource).to receive(:find).and_return(platform_report.merge("crosstabs" => [existing]))

      patch pins_path, params: existing.merge(unpin: "1", return_to: project_page)

      expect(reports_resource).to have_received(:pin_crosstabs).with(survey_id, [])
      expect(flash[:notice]).to eq t_cross("unpinned")
    end

    it "sends the list unchanged for a pair that is not pinned" do
      patch pins_path, params: { question: "x", by: "y", unpin: "1", return_to: project_page }

      expect(reports_resource).to have_received(:pin_crosstabs).with(
        survey_id, [{ question: "q-2", by: "q-3" }, { question: "q-1", by: "channel" }]
      )
    end
  end

  describe "rights" do
    let(:manager) { create(:projekt_manager) }

    before do
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)
    end

    it "denies the preview and the pinning without the right to update the phase" do
      get preview_path, params: { question: "q-1", by: "channel" }
      expect(response).to have_http_status(:found)
      expect(response).not_to redirect_to(preview_path)
      expect(flash[:alert]).to be_present

      patch pins_path, params: new_pair.merge(return_to: project_page)
      expect(response).to have_http_status(:found)
      expect(response).not_to redirect_to(project_page)
      expect(flash[:notice]).to be_blank
      expect(flash[:alert]).to be_present

      expect(reports_resource).not_to have_received(:crosstab)
      expect(reports_resource).not_to have_received(:pin_crosstabs)
      expect(ProjektEvaluations::GeneratePhaseEvaluation).not_to have_received(:refresh_regular_stats)
    end
  end
end
