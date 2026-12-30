require "rails_helper"
require "mitmachbox/error"

# The project tab „Presse & Veröffentlichung“: phase selection, the embedded
# publication switches and the editable press figures.
describe "Project tab Presse & Veröffentlichung", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let(:path) { press_adm_projekts_projekt_path(projekt) }
  let(:evaluation_status) { :completed }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: evaluation_status, generated_at: Time.current,
      data: { "totals" => { "total_participants" => 12 } }
    )
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    login_as(admin)
  end

  def add_phase(factory, order, stats = {}, attributes = {})
    phase = create(factory, { projekt: projekt, active: true, given_order: order, phase_tab_name: "Phase #{order}",
                              start_date: Date.new(2026, 3, order), end_date: Date.new(2026, 4, order) }.merge(attributes))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
              "stats" => stats.stringify_keys }
    )
    phase
  end

  def page
    Capybara.string(response.body)
  end

  def setting
    ProjektPressSetting.find_by(projekt_id: projekt.id)
  end

  def t_de(key, **options)
    I18n.t("adm.projekts.projekts.press.#{key}", locale: :de, **options)
  end

  describe "access and the tab" do
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5) }

    it "shows the tab label to a project manager and marks it as the current tab" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
      manager.user.update_column(:locale, "de")
      login_as(manager.user)

      get path

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("h1, h2", text: "Presse & Veröffentlichung")
      expect(page).to have_css("a[aria-current='page']", text: "Presse & Veröffentlichung")
    end

    it "explains the tab in the hint next to the title and parts the sections with dividers" do
      admin = create(:administrator)
      admin.user.update_column(:locale, "de")
      login_as(admin.user)

      get path

      expect(page).to have_css(".adm-hint .adm-hint__text", text: t_de("intro"), visible: :all)
      expect(page).not_to have_css(".kern-container > p.kern-body", text: t_de("intro"))
      expect(page).to have_css("hr.kern-divider + section#press-publish")
      expect(page).to have_css("hr.kern-divider + section#press-content")
    end

    it "links the tab from the evaluation page" do
      get evaluation_adm_projekts_projekt_path(projekt)

      expect(page).to have_link("Presse & Veröffentlichung", href: path)
    end

    it "does not show the tab to a manager who may only handle contributions, and refuses the page" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)

      get phases_adm_projekts_projekt_path(projekt)
      expect(page).not_to have_link(href: path)

      get path
      expect(response).to redirect_to(root_path)
    end

    it "refuses a non-manager like the evaluation page" do
      login_as(create(:user))

      get evaluation_adm_projekts_projekt_path(projekt)
      evaluation_status_code = response.status
      evaluation_location = response.location

      get path

      expect(response.status).to eq(evaluation_status_code)
      expect(response.location).to eq(evaluation_location)
    end

    it "refuses the writes to a contribution-only manager" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)

      patch update_press_content_adm_projekts_projekt_path(projekt), params: { content: { headline: "Hallo" } }
      expect(response).to redirect_to(root_path)

      patch update_press_phases_adm_projekts_projekt_path(projekt), params: { phase_ids: [phase.id] }
      expect(response).to redirect_to(root_path)

      expect(setting).to be_nil
    end
  end

  describe "the Mitmachbox result board" do
    it "loads the board of the first Mitmachbox phase with a survey into a lazy frame" do
      allow(Mitmachbox).to receive(:configured?).and_return(true)
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: nil)
      phase = create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 7)
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 8)

      get path

      frame = page.find("turbo-frame#mitmachbox_result_tafel")
      expect(frame["src"]).to eq mitmachbox_result_tafel_section_adm_projekts_phase_path(phase)
      expect(frame["loading"]).to eq "lazy"
      expect(frame).to have_text t_de("result_tafel_loading")
    end

    it "shows the frame without a completed evaluation too" do
      allow(Mitmachbox).to receive(:configured?).and_return(true)
      evaluation.destroy!
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 7)

      get path

      expect(page).to have_css("turbo-frame#mitmachbox_result_tafel")
    end

    it "shows no frame without a Mitmachbox survey or without the integration" do
      allow(Mitmachbox).to receive(:configured?).and_return(true)
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: nil)

      get path
      expect(page).to have_no_css("turbo-frame#mitmachbox_result_tafel")

      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 7)
      allow(Mitmachbox).to receive(:configured?).and_return(false)
      get path
      expect(page).to have_no_css("turbo-frame#mitmachbox_result_tafel")
    end
  end

  describe "without a completed evaluation" do
    let(:evaluation_status) { :processing }

    it "says so and offers neither prefill nor forms" do
      evaluation.update!(generated_at: nil)
      add_phase(:proposal_phase, 1, proposals_count: 5)

      get path

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_de("no_evaluation"))
      expect(page).not_to have_css("form[action='#{update_press_content_adm_projekts_projekt_path(projekt)}']")
      expect(page).not_to have_text(t_de("content.suggested"))
    end

    it "does not fail for a project without any evaluation" do
      other = create(:projekt)

      get press_adm_projekts_projekt_path(other)

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_de("no_evaluation"))
    end
  end

  describe "the phases" do
    let(:select_path) { update_press_phases_adm_projekts_projekt_path(projekt) }

    it "offers no checkboxes for a single phase" do
      add_phase(:proposal_phase, 1, proposals_count: 5)

      get path

      expect(page).to have_text(t_de("sources.title"))
      expect(page).not_to have_css("input[type=checkbox][name='phase_ids[]']")
    end

    it "offers one checked checkbox per phase when there are several" do
      first = add_phase(:proposal_phase, 1, proposals_count: 5)
      second = add_phase(:budget_phase, 2, investments_count: 8)

      get path

      expect(page).to have_css("input[type=checkbox][name='phase_ids[]']", count: 2)
      expect(page).to have_checked_field(first.title)
      expect(page).to have_checked_field(second.title)
      expect(page).to have_text(t_de("sources.hint"))
    end

    it "saves a selection and shows it" do
      first = add_phase(:proposal_phase, 1, proposals_count: 5)
      second = add_phase(:budget_phase, 2, investments_count: 8)

      patch select_path, params: { phase_ids: [second.id] }

      expect(response).to redirect_to(path)
      expect(flash[:notice]).to eq("Gespeichert.")
      expect(setting.phase_ids).to eq([second.id])

      follow_redirect!
      expect(page).to have_unchecked_field(first.title)
      expect(page).to have_checked_field(second.title)
    end

    it "refuses an empty selection and stores nothing" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      add_phase(:budget_phase, 2, investments_count: 8)

      patch select_path, params: { phase_ids: [] }

      expect(response).to redirect_to(path)
      expect(flash[:alert]).to eq("Bitte mindestens eine Phase auswählen.")
      expect(setting).to be_nil
    end

    it "refuses a missing or malformed selection without a 500" do
      add_phase(:proposal_phase, 1, proposals_count: 5)

      patch select_path
      expect(flash[:alert]).to eq("Bitte mindestens eine Phase auswählen.")

      patch select_path, params: { phase_ids: "7" }
      expect(flash[:alert]).to eq("Bitte mindestens eine Phase auswählen.")

      patch select_path, params: { phase_ids: [999_999] }
      expect(flash[:alert]).to eq("Bitte mindestens eine Phase auswählen.")
      expect(setting).to be_nil
    end

    it "accepts integer ids from a JSON client" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      second = add_phase(:budget_phase, 2, investments_count: 8)

      patch select_path, params: { phase_ids: [second.id] }, as: :json

      expect(response).to redirect_to(path)
      expect(setting.phase_ids).to eq([second.id])
    end

    it "gives the two save buttons distinct names and labels the phase fieldset with its heading" do
      add_phase(:proposal_phase, 1, proposals_count: 5)
      add_phase(:budget_phase, 2, investments_count: 8)

      get path

      expect(page).to have_css("button[aria-label='Phasen speichern']", text: "Speichern")
      expect(page).to have_css("button[aria-label='Zahlen speichern']", text: "Speichern")
      fieldset = page.find("form[action='#{select_path}'] fieldset")
      expect(fieldset["aria-labelledby"]).to eq("press-sources-title")
      expect(page).to have_css("h2#press-sources-title", text: "Phasen")
      expect(fieldset).not_to have_css("legend")
    end

    it "names the empty selection and lets the admin choose again when a saved selection lost all its phases (R3)" do
      gone = add_phase(:proposal_phase, 1, proposals_count: 5)
      current = add_phase(:budget_phase, 2, investments_count: 8)
      ProjektPressSetting.create!(projekt: projekt, phase_ids: [gone.id])
      gone.update_column(:active, false)

      get path

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_de("sources.empty"))
      expect(page).to have_css("input[type=checkbox][name='phase_ids[]']", count: 1)
      expect(page).to have_unchecked_field(current.title)
      expect(page).to have_field("content[headline]", with: "")
      expect(page).to have_field("content[dank]", with: "")
      expect(page).not_to have_text(t_de("content.suggested"))
    end
  end

  # M3: a regeneration keeps the rows of the last completed run
  describe "while the evaluation regenerates" do
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: 4) }

    before do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      ProjektPressSetting.create!(projekt: projekt, content: { "headline" => "Gespeichert" },
                                  texts: { "press_release" => { "status" => "done", "text" => "Fertiger Text" } })
      evaluation.update!(status: :processing, data: {})
    end

    it "keeps the saved figures, the graphics and the texts usable" do
      get path

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_text(t_de("no_evaluation"))
      expect(page).to have_field("content[headline]", with: "Gespeichert")
      expect(page).to have_css("#press-graphics")
      expect(page).to have_css("#press-texts textarea", text: "Fertiger Text")
    end
  end

  describe "the publication switches" do
    let!(:proposal) { add_phase(:proposal_phase, 1, proposals_count: 5) }
    let!(:budget) { add_phase(:budget_phase, 2, investments_count: 8) }
    let(:tab_form_action) { update_evaluation_visibility_adm_projekts_projekt_path(projekt, return_to: "press") }

    it "embeds the visibility form with every phase and its sections" do
      get path

      form = page.find("form[action='#{tab_form_action}']")
      expect(form).to have_css("input[type=checkbox][name^='projekt_phase_evaluation_visibilities[#{proposal.id}]']", visible: :all)
      expect(form).to have_css("input[type=checkbox][name^='projekt_phase_evaluation_visibilities[#{budget.id}]']", visible: :all)
      expect(form).to have_css("details.evaluation-visibility-group", count: 2, visible: :all)
      expect(form).to have_no_css("details.evaluation-visibility-group[open]", visible: :all)
      expect(form["data-controller"]).to include("adm--visibility-autosave")
      expect(page).to have_text(t_de("publish.title"))
      expect(page).to have_text(t_de("publish.hint"))
    end

    it "keeps the evaluation visibility page working with the same form" do
      get evaluation_visibility_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("form[action='#{update_evaluation_visibility_adm_projekts_projekt_path(projekt)}'] " \
                               "input[type=checkbox][name^='projekt_phase_evaluation_visibilities[#{proposal.id}]']")
      expect(page).to have_css("button[data-on-label='Alle aus'][data-off-label='Alle ein']", minimum: 1)
      expect(page).to have_css("details.evaluation-visibility-group[open]", minimum: 1)
    end

    it "leaves the other switches as they were when one is changed from the tab's form (regression)" do
      proposal.build_projekt_phase_evaluation_visibility(show_kpis: true, show_ranking: true).save!
      budget.build_projekt_phase_evaluation_visibility(show_kpis: true, show_timeline: true).save!

      get path
      form = page.find("form[action='#{tab_form_action}']")
      fields = {}
      form.all("input[type=checkbox]", visible: :all).each do |box|
        fields[box[:name]] = box[:checked].present? ? "1" : "0"
      end
      expect(fields["projekt_phase_evaluation_visibilities[#{proposal.id}][show_kpis]"]).to eq("1")
      expect(fields["projekt_phase_evaluation_visibilities[#{budget.id}][show_timeline]"]).to eq("1")

      fields["projekt_phase_evaluation_visibilities[#{proposal.id}][show_timeline]"] = "1"
      params = fields.each_with_object({}) do |(name, value), memo|
        match = name.match(/\[(\d+)\]\[(show_\w+)\]/)
        (memo[match[1]] ||= {})[match[2]] = value
      end

      patch update_evaluation_visibility_adm_projekts_projekt_path(projekt),
            params: { projekt_phase_evaluation_visibilities: params }, as: :json

      expect(response).to have_http_status(:no_content)
      proposal_row = proposal.reload.projekt_phase_evaluation_visibility
      budget_row = budget.reload.projekt_phase_evaluation_visibility
      expect([proposal_row.show_kpis, proposal_row.show_ranking, proposal_row.show_timeline]).to eq([true, true, true])
      expect([budget_row.show_kpis, budget_row.show_timeline, budget_row.show_questions]).to eq([true, true, false])
    end

    # M14: a save without JS returns to the page it came from
    it "returns a save without JS to the press tab" do
      patch tab_form_action, params: { projekt_phase_evaluation_visibilities: { proposal.id => { show_kpis: "1" } } }

      expect(response).to redirect_to(press_adm_projekts_projekt_path(projekt, anchor: "press-publish"))
    end

    it "returns other saves without JS to the visibility page, whatever else return_to says" do
      [nil, "https://evil.example", "evaluation"].each do |return_to|
        patch update_evaluation_visibility_adm_projekts_projekt_path(projekt, return_to: return_to),
              params: { projekt_phase_evaluation_visibilities: { proposal.id => { show_kpis: "1" } } }

        expect(response).to redirect_to(evaluation_visibility_adm_projekts_projekt_path(projekt))
      end
    end
  end

  describe "the press figures" do
    let(:content_path) { update_press_content_adm_projekts_projekt_path(projekt) }
    let!(:phase) { add_phase(:proposal_phase, 1, proposals_count: 5, unique_participants: 12) }

    it "shows the prefill from the evaluation with the suggestion note" do
      get path

      expect(page).to have_text(t_de("content.title"))
      expect(page).to have_text("Vorschlag aus der Auswertung, noch nicht gespeichert.")
      expect(page).to have_field("content[headline]", with: t_de("prefill.headline"))
      expect(page).to have_field("content[dank]", with: /Danke! 12 Menschen haben mitgemacht\./)
      expect(page).to have_css("input[name='content[kennzahlen][][value]']", visible: :all)
      expect(page).to have_field("content[naechste_schritte]", with: "")
      expect(page).to have_text(t_de("content.naechste_schritte_hint"))
    end

    it "offers the figures of the phases as take-over options: number, label and phase title" do
      get path

      option = page.first("select[data-action='change->adm--mitmachbox-result-tafel#takeOver'] option[data-value]",
                          visible: :all)
      expect(option).to be_present
      expect(option.text).to match(/\A5 · .+ \(#{Regexp.escape(phase.title)}\)\z/)
      expect(option["data-value"]).to eq("5")
      expect(page).to have_css("form[data-controller='adm--mitmachbox-result-tafel']")
    end

    # 107
    it "names the Dank the evaluation suggests now when the saved one names another number" do
      Press::Content.new(projekt)
                    .save!("headline" => "Ergebnis", "dank" => "Danke! 3 Menschen haben mitgemacht.")

      get path

      hint = page.find("#press_content_dank_update")
      expect(hint).to have_text(t_de("content.dank_update", dank: "Danke! 12 Menschen haben mitgemacht."))
      button = hint.find("button[type='button']", text: t_de("content.dank_take_over"))
      expect(button["data-dank"]).to eq("Danke! 12 Menschen haben mitgemacht.")
      expect(page.find_field("content[dank]")["aria-describedby"]).to eq("press_content_dank_update")
    end

    it "names no other Dank while the saved one fits the evaluation" do
      Press::Content.new(projekt).save!("headline" => "Ergebnis", "dank" => "Danke an 12 Menschen!")

      get path

      expect(page).not_to have_css("#press_content_dank_update")
    end

    it "escapes the phase title in the take-over options" do
      phase.update!(phase_tab_name: "<script>alert(1)</script>")

      get path

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
    end

    it "saves the values and flashes Gespeichert" do
      patch content_path, params: { content: {
        headline: "Das haben Sie gesagt", dank: "Danke!", naechste_schritte: "Im Frühjahr geht es weiter.",
        kennzahlen: [{ value: "5", label: "Vorschläge" }, { value: "", label: "" }, { value: "12", label: "Menschen" }]
      } }

      expect(response).to redirect_to(path)
      expect(flash[:notice]).to eq("Gespeichert.")
      expect(setting.content).to eq(
        "headline" => "Das haben Sie gesagt", "dank" => "Danke!",
        "naechste_schritte" => "Im Frühjahr geht es weiter.",
        "kennzahlen" => [{ "value" => "5", "label" => "Vorschläge" }, { "value" => "12", "label" => "Menschen" }]
      )

      follow_redirect!
      expect(page).to have_field("content[headline]", with: "Das haben Sie gesagt")
      expect(page).not_to have_text("Vorschlag aus der Auswertung, noch nicht gespeichert.")
    end

    it "re-renders with 422, the typed values and the German error for a headline over its limit" do
      patch content_path, params: { content: {
        headline: "x" * 41, dank: "Mein Dank", naechste_schritte: "Später",
        kennzahlen: [{ value: "7", label: "Etwas" }]
      } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(page).to have_css("a[aria-current='page']", text: "Presse & Veröffentlichung")
      expect(page).to have_text("Überschrift ist zu lang (höchstens 40 Zeichen).")
      expect(page).to have_field("content[headline]", with: "x" * 41)
      expect(page).to have_field("content[dank]", with: "Mein Dank")
      expect(page).to have_field("content[naechste_schritte]", with: "Später")
      expect(page).to have_css("input[name='content[kennzahlen][][value]'][value='7']", visible: :all)
      expect(setting).to be_nil
    end

    it "answers 422 and not 500 for content that is not a hash" do
      patch content_path, params: { content: "x" }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(page).to have_text(t_de("content.invalid"))
      expect(setting).to be_nil

      patch content_path

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "answers 422 and not 500 for content that is not a hash sent as JSON" do
      patch content_path, params: { content: "x" }, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(setting).to be_nil
    end

    it "refuses more than four figures with 422" do
      patch content_path, params: { content: { kennzahlen: (1..5).map { |i| { value: i.to_s, label: "L#{i}" } } } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(page).to have_text("Es sind höchstens 4 Kennzahlen möglich.")
      expect(setting).to be_nil
    end

    it "escapes saved values" do
      ProjektPressSetting.create!(projekt: projekt,
                                  content: { "headline" => "<b>fett</b>", "dank" => "\"><script>x</script>" })

      get path

      expect(response.body).not_to include("<b>fett</b>")
      expect(response.body).not_to include("<script>x</script>")
      expect(page).to have_field("content[headline]", with: "<b>fett</b>")
    end
  end

  # M11: the sections are rendered directly, no slot lookup
  describe "the graphics and texts sections" do
    before { add_phase(:proposal_phase, 1, proposals_count: 5) }

    it "renders the graphics and, with Consul AI, the texts" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)

      get path

      expect(page).to have_css("#press-graphics")
      expect(page).to have_css("#press-press-graphics")
      expect(page).to have_css("#press-texts")
    end

    it "leaves the texts out without Consul AI" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)

      get path

      expect(page).to have_css("#press-graphics")
      expect(page).not_to have_css("#press-texts")
    end

    # 108: an empty box would look broken while Chrome draws the preview
    it "says in the preview's box that the preview is being made" do
      figures = [{ "value" => "5", "label" => "Vorschläge" }]
      Press::Content.new(projekt).save!("headline" => "Ergebnis", "kennzahlen" => figures)

      get path

      box = page.find("[data-press-graphic='ergebnis'] .press-graphic-preview")
      expect(box).to have_css("span", text: t_de("graphics.preview_loading"))
      expect(box).to have_css("img[loading='lazy'][onerror]")
    end

    it "does not look the partials up any more" do
      template = Rails.root.join("app/views/adm/projekts/projekts/press.html.erb").read

      expect(template).not_to include("lookup_context")
    end
  end

  describe "queries" do
    def phase_queries
      tables = [ProjektPhase::Translation.table_name, ProjektPhaseSetting.table_name]
      queries = []
      count = lambda do |*, payload|
        queries << payload[:sql] if tables.any? { |table| payload[:sql].include?(table) }
      end
      ActiveSupport::Notifications.subscribed(count, "sql.active_record") { get path }
      expect(response).to have_http_status(:ok)
      queries.size
    end

    it "reads the titles and switches of the phases without a query per phase" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      add_phase(:mitmachbox_phase, 1, responses_total: 4)
      add_phase(:mitmachbox_phase, 2, responses_total: 5)
      two = phase_queries

      add_phase(:mitmachbox_phase, 3, responses_total: 6)
      add_phase(:mitmachbox_phase, 4, responses_total: 7)

      expect(phase_queries).to eq(two)
    end
  end
end
