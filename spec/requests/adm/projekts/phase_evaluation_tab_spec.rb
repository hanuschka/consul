require "rails_helper"
require "mitmachbox/error"

# The tab "Auswertung" of a phase: the evaluation of this one phase (the same
# page as the one below the project evaluation) between the phase tabs.
describe "Phase tab Auswertung", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let(:tab_label) { I18n.t("adm.projekts.phases.projekt_phase.evaluation", locale: :de) }

  let(:results_resource) { instance_double(Mitmachbox::Resources::Results, find: nil) }
  let(:reports_resource) { instance_double(Mitmachbox::Resources::Reports, find: nil) }
  let(:client) { instance_double(Mitmachbox::Client, results: results_resource, reports: reports_resource) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    # The Mitmachbox section asks the platform for live figures; here it is not reachable.
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  def create_phase(type)
    attributes = { projekt: projekt, type: type, active: true }
    attributes[:mitmachbox_survey_id] = 7 if type == "ProjektPhase::MitmachboxPhase"
    create(:projekt_phase, **attributes)
  end

  def create_row(phase, status: :completed, data: nil, evaluation_status: :completed)
    evaluation = projekt.projekt_evaluation || projekt.create_projekt_evaluation!(status: evaluation_status,
                                                                                  generated_at: Time.current)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: status, generated_at: Time.current,
      data: data || { "phase_id" => phase.id, "phase_title" => "Marktplatz", "phase_type" => phase.type,
                      "regular_generated_at" => Time.current.iso8601, "stats" => {} }
    )
  end

  def page
    Capybara.string(response.body)
  end

  describe "the tab" do
    before { login_as(admin) }

    %w[
      ProjektPhase::ProposalPhase ProjektPhase::VotingPhase ProjektPhase::BudgetPhase
      ProjektPhase::CommentPhase ProjektPhase::MitmachboxPhase
    ].each do |type|
      describe type do
        let!(:phase) { create_phase(type) }

        it "is in the phase nav as the last tab" do
          get duration_adm_projekts_phase_path(phase)

          tabs = page.all("a[href*='/phases/#{phase.id}/']")
          expect(tabs.last[:href]).to eq evaluation_adm_projekts_phase_path(phase)
          expect(tabs.last).to have_text tab_label
        end

        it "shows the evaluation of the phase when its row is completed" do
          create_row(phase)

          get evaluation_adm_projekts_phase_path(phase)

          expect(response).to have_http_status(:ok)
          expect(page).to have_css("section[data-section='kpis'][data-phase-id='#{phase.id}']")
          expect(page).to have_css("[data-controller='adm--phase-regenerate'] " \
                                   "custom-tabs[data-controller='adm--evaluation-tabs']")
          expect(page).to have_css(".breadcrumb-item", text: tab_label)
          expect(page).not_to have_text "Noch keine Auswertung"
        end

        it "shows the evaluation while the project evaluation is only pending" do
          create_row(phase, evaluation_status: :pending)

          get evaluation_adm_projekts_phase_path(phase)

          expect(response).to have_http_status(:ok)
          expect(page).to have_css("section[data-section='kpis'][data-phase-id='#{phase.id}']")
        end
      end
    end

    it "shows the section of the Mitmachbox phase" do
      phase = create_phase("ProjektPhase::MitmachboxPhase")
      create_row(phase)

      get evaluation_adm_projekts_phase_path(phase)

      expect(page).to have_css(".mitmachbox-evaluation")
    end

    it "shows the phase tabs and not the back button to the evaluation" do
      phase = create_phase("ProjektPhase::ProposalPhase")
      create_row(phase)

      get evaluation_adm_projekts_phase_path(phase)

      expect(page).to have_css("a[href='#{duration_adm_projekts_phase_path(phase)}']")
      expect(page).not_to have_css("a[href='#{evaluation_adm_projekts_projekt_path(projekt)}'].breadcrumb-item--back")
    end

    describe "without an evaluation of the phase" do
      let!(:phase) { create_phase("ProjektPhase::ProposalPhase") }
      let(:regenerate_url) { regenerate_phase_evaluation_adm_projekts_projekt_path(projekt, phase_id: phase.id) }
      let(:status_url) { phase_evaluation_status_adm_projekts_projekt_path(projekt, phase_id: phase.id) }

      it "shows the empty state with the button that starts the generation" do
        get evaluation_adm_projekts_phase_path(phase)

        expect(response).to have_http_status(:ok)
        expect(page).to have_text "Noch keine Auswertung"
        expect(page).to have_text "Die Auswertung fasst die Ergebnisse dieser Phase zusammen " \
                                  "und lässt sich auf der Projektseite veröffentlichen."
        expect(page).to have_css("[data-controller='adm--phase-regenerate']" \
                                 "[data-adm--phase-regenerate-status-url-value='#{status_url}']")
        expect(page).to have_css("a[href='#{regenerate_url}'][data-action='click->adm--phase-regenerate#start']",
                                 text: "Auswertung erzeugen")
        expect(page).not_to have_css("section[data-section='kpis']")
      end

      it "shows the empty text but no button that starts the generation to a user who may not change the project" do
        allow_any_instance_of(Adm::Projekts::ProjektPolicy).to receive(:update?).and_return(false)

        get evaluation_adm_projekts_phase_path(phase)

        expect(response).to have_http_status(:ok)
        expect(page).to have_text "Noch keine Auswertung"
        expect(page).not_to have_css("a[href='#{regenerate_url}']")
        expect(page).not_to have_text "Auswertung erzeugen"
      end

      it "shows the empty state when the row is not completed and the loading state while it runs" do
        create_row(phase, status: :processing, data: {}, evaluation_status: :pending)

        get evaluation_adm_projekts_phase_path(phase)

        expect(response).to have_http_status(:ok)
        expect(page).to have_css("[data-adm--phase-regenerate-target='loading']:not([hidden])")
        expect(page).to have_css("[data-adm--phase-regenerate-target='content'][hidden]", visible: :all)
      end

      it "offers the retry for a failed row" do
        create_row(phase, status: :failed, data: {}, evaluation_status: :pending)

        get evaluation_adm_projekts_phase_path(phase)

        expect(response).to have_http_status(:ok)
        expect(page).to have_css("a[href='#{regenerate_url}']")
        expect(page).to have_css("[data-adm--phase-regenerate-target='loading'][hidden]", visible: :all)
      end
    end
  end

  describe "the evaluation page of the phase below the project evaluation" do
    let!(:phase) { create_phase("ProjektPhase::ProposalPhase") }

    before do
      login_as(admin)
      create_row(phase)
    end

    it "still renders with the back button to the project evaluation" do
      get evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id)

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("section[data-section='kpis'][data-phase-id='#{phase.id}']")
      expect(page).to have_css("a[href='#{evaluation_adm_projekts_projekt_path(projekt)}']")
      expect(page).to have_css("[data-controller='adm--phase-regenerate']")
    end

    it "redirects to the project evaluation unless that one is completed" do
      projekt.projekt_evaluation.update!(status: :pending)

      get evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id)

      expect(response).to redirect_to(evaluation_adm_projekts_projekt_path(projekt))
    end

    it "redirects to the project evaluation for a phase without a row" do
      other = create_phase("ProjektPhase::CommentPhase")

      get evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: other.id)

      expect(response).to redirect_to(evaluation_adm_projekts_projekt_path(projekt))
    end
  end

  describe "without the right to see the evaluation" do
    let!(:phase) { create_phase("ProjektPhase::ProposalPhase") }

    before do
      create_row(phase)
      login_as(create(:user))
    end

    it "refuses the way the other phase actions do" do
      get evaluation_adm_projekts_phase_path(phase)

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
    end
  end

  describe "the hint at the title of a Mitmachbox phase" do
    it "says the page is live and the footer shows the hourly state" do
      text = I18n.t("adm.projekts.phases.evaluation.mitmachbox_intro.text", locale: :de)

      expect(text).to include "live"
      expect(text).to include "stündlich"
      expect(text).not_to include "dieselben Antworten"
    end
  end

  describe "the orphaned visibility view" do
    it "is gone" do
      expect(Dir.glob(Rails.root.join("app/views/adm/projekts/phases/evaluation_visibility*"))).to be_empty
    end
  end
end
