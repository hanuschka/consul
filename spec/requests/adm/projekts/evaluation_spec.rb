require "rails_helper"

describe "Projekt evaluation in /adm" do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let!(:proposal_phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let!(:comment_phase) { create(:comment_phase, projekt: projekt, active: true) }
  let!(:voting_phase) { create(:voting_phase, projekt: projekt, active: true) }
  let(:admin) { create(:administrator).user }
  let(:t_scope) { "adm.projekts.projekts.evaluation" }

  before do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)
    create(:proposal, projekt_phase: proposal_phase)
    create(:comment, commentable: comment_phase)
    login_as(admin)
  end

  def generate
    ProjektEvaluations::GenerateEvaluation.call(projekt)
  end

  describe "the overview page" do
    it "offers to generate an evaluation when there is none" do
      get evaluation_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include I18n.t("#{t_scope}.not_generated_title")
    end

    it "shows the progress while the evaluation is generated" do
      projekt.create_projekt_evaluation!(status: :processing)

      get evaluation_adm_projekts_projekt_path(projekt)

      expect(response.body).to include evaluation_status_adm_projekts_projekt_path(projekt)
      expect(response.body).not_to include I18n.t("#{t_scope}.not_generated_title")
    end

    it "offers a retry when the evaluation failed" do
      projekt.create_projekt_evaluation!(status: :failed)

      get evaluation_adm_projekts_projekt_path(projekt)

      expect(response.body).to include I18n.t("#{t_scope}.failed_title")
    end

    it "lists the phases of a completed evaluation" do
      generate

      get evaluation_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include report_summary_adm_projekts_projekt_path(projekt)
      expect(response.body).not_to include I18n.t("#{t_scope}.failed_title")
    end
  end

  describe "the phase pages" do
    it "opens every evaluated phase of a completed evaluation" do
      generate

      [proposal_phase, comment_phase, voting_phase].each do |phase|
        get evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id)

        expect(response).to have_http_status(:ok), "phase #{phase.type} answered #{response.status}"
      end

      get report_summary_adm_projekts_projekt_path(projekt)

      expect(response).to have_http_status(:ok)
    end

    it "sends the admin back to the overview while there is no completed evaluation" do
      projekt.create_projekt_evaluation!(status: :processing)

      get evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)
      expect(response).to redirect_to evaluation_adm_projekts_projekt_path(projekt)

      get report_summary_adm_projekts_projekt_path(projekt)
      expect(response).to redirect_to evaluation_adm_projekts_projekt_path(projekt)

      get evaluation_pdf_options_adm_projekts_projekt_path(projekt)
      expect(response).to redirect_to evaluation_adm_projekts_projekt_path(projekt)
    end

    it "sends the admin back to the overview for a phase without a row" do
      generate
      other_phase = projekt.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true)

      get evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: other_phase.id)

      expect(response).to redirect_to evaluation_adm_projekts_projekt_path(projekt)
    end
  end

  describe "generating" do
    it "marks the evaluation as processing and queues the job" do
      expect do
        post generate_evaluation_adm_projekts_projekt_path(projekt)
      end.to have_enqueued_job(ProjektEvaluations::GenerateEvaluationJob).with(projekt.id)

      expect(response).to redirect_to evaluation_adm_projekts_projekt_path(projekt)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekts.generate_evaluation.started")
      expect(projekt.reload.projekt_evaluation).to be_processing
    end

    it "queues the regeneration of one phase and answers with JSON" do
      expect do
        post regenerate_phase_evaluation_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)
      end.to have_enqueued_job(ProjektEvaluations::GeneratePhaseEvaluationJob)

      row = projekt.reload.projekt_evaluation.projekt_phase_evaluations.sole
      expect(response.parsed_body).to eq("status" => "processing", "projekt_phase_evaluation_id" => row.id)
    end

    it "queues the regeneration of the regular stats and of the AI stats" do
      expect do
        post regenerate_phase_regular_stats_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)
        post regenerate_phase_ai_stats_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)
      end.to have_enqueued_job(ProjektEvaluations::RegeneratePhaseRegularStatsJob)
        .and have_enqueued_job(ProjektEvaluations::RegeneratePhaseAiStatsJob)
    end

    it "reports the status of the evaluation and of a phase" do
      get evaluation_status_adm_projekts_projekt_path(projekt)
      expect(response.parsed_body).to eq("status" => "pending", "generated_at" => nil)

      evaluation = generate

      get evaluation_status_adm_projekts_projekt_path(projekt)
      expect(response.parsed_body).to eq("status" => "completed",
                                         "generated_at" => evaluation.reload.generated_at.iso8601)

      get phase_evaluation_status_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)
      expect(response.parsed_body).to include("status" => "completed", "error" => false)
    end
  end

  describe "visibility for citizens" do
    it "releases a section and answers with the tabs citizens see" do
      generate

      patch toggle_evaluation_section_visibility_adm_projekts_projekt_path(projekt),
            params: { phase_id: proposal_phase.id, section_key: "timeline", visible: "true" }

      expect(response.parsed_body).to eq("tabs" => { "poll_stats" => false, "stats" => true, "ai" => false })
    end

    it "releases a whole tab before the evaluation exists through the phase setting" do
      patch toggle_evaluation_tab_visibility_adm_projekts_projekt_path(projekt),
            params: { phase_id: proposal_phase.id, tab: "ai", visible: "true" }

      expect(response.parsed_body).to eq("tabs" => { "poll_stats" => false, "stats" => false, "ai" => true })
    end

    it "shows the visibility page and saves it" do
      get evaluation_visibility_adm_projekts_projekt_path(projekt, phase_id: proposal_phase.id)
      expect(response).to have_http_status(:ok)

      patch update_evaluation_visibility_adm_projekts_projekt_path(projekt),
            params: { phase_id: proposal_phase.id,
                      projekt_phase_evaluation_visibilities: { proposal_phase.id.to_s => { show_kpis: "1" } } }

      expect(response).to redirect_to evaluation_visibility_adm_projekts_projekt_path(projekt,
                                                                                    phase_id: proposal_phase.id)
      expect(proposal_phase.reload.projekt_phase_evaluation_visibility.visible_sections).to eq ["kpis"]
    end

    it "answers the JSON save with no content" do
      patch update_evaluation_visibility_adm_projekts_projekt_path(projekt, format: :json),
            params: { projekt_phase_evaluation_visibilities: { proposal_phase.id.to_s => { show_kpis: "1" } } }

      expect(response).to have_http_status(:no_content)
    end
  end

  describe "rights" do
    it "lets a projekt manager who manages the projekt generate the evaluation" do
      manager = create(:projekt_manager_assignment, :manage, projekt: projekt).projekt_manager.user
      login_as(manager)

      get evaluation_adm_projekts_projekt_path(projekt)
      expect(response).to have_http_status(:ok)

      expect do
        post generate_evaluation_adm_projekts_projekt_path(projekt)
      end.to have_enqueued_job(ProjektEvaluations::GenerateEvaluationJob)
    end

    it "keeps out a projekt manager without rights on the projekt" do
      login_as(create(:projekt_manager).user)

      get evaluation_adm_projekts_projekt_path(projekt)
      expect(response).to redirect_to root_path

      expect do
        post generate_evaluation_adm_projekts_projekt_path(projekt)
      end.not_to have_enqueued_job(ProjektEvaluations::GenerateEvaluationJob)
      expect(projekt.reload.projekt_evaluation).to be_nil
    end
  end
end
