# The statements found in the contributions of a phase, marked in the original
# text. The texts are read from the contributions on every request.
class Adm::Projekts::EvaluationStatementsController < Adm::Projekts::BaseController
  PER_PAGE = 20

  before_action :set_projekt_phase
  before_action :no_store

  def show
    @run_status = ::EvaluationStatements::Run.status(@projekt_phase)
    load_contributions unless @run_status == "processing"

    @breadcrumbs = [
      { name: @projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt) },
      { name: @projekt_phase.title },
      { name: t("adm.projekts.phases.evaluation.title"),
        url: evaluation_adm_projekts_phase_path(@projekt_phase, tab: "ai") },
      { name: t(".title") }
    ]
  end

  # A second click while a run is going on just joins it.
  def create
    started = ::EvaluationStatements::Run.start(@projekt_phase, restart: params[:restart].present?)
    return head :unprocessable_entity unless started || ::EvaluationStatements::Run.running?(@projekt_phase.reload)

    render json: { status: "processing" }
  end

  def status
    render json: { status: ::EvaluationStatements::Run.status(@projekt_phase) }
  end

  private

    # Left out during a run: it reads every text of the phase, and the page
    # shows only the progress until it reloads.
    def load_contributions
      @overview = ::EvaluationStatements::Overview.new(@projekt_phase)
      @pagy, ids = pagy(@overview.ids, limit: PER_PAGE)
      @entries = @overview.entries(ids)
    end

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      @projekt = @projekt_phase.projekt
      authorize @projekt_phase, :update?, policy_class: Adm::Projekts::ProjektPhasePolicy

      raise ActiveRecord::RecordNotFound unless ::EvaluationStatements.enabled_for?(@projekt_phase)
    end

    def no_store
      response.headers["Cache-Control"] = "no-store"
    end
end
