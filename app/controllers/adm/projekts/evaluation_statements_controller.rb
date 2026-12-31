# The statements found in the contributions of a phase: by theme, and marked in
# the original text. The texts are read from the contributions on every request.
class Adm::Projekts::EvaluationStatementsController < Adm::Projekts::BaseController
  include Adm::Projekts::EvaluationStatementsAccess

  before_action :refuse_during_run, only: :download

  VIEWS = %w[themes unassigned dismissed contributions].freeze
  CONTRIBUTIONS_PER_PAGE = 20
  STATEMENTS_PER_PAGE = 50

  def show
    @run_status = ::EvaluationStatements::Run.status(@projekt_phase)
    @first_run_finished = @run_status == "completed" || @projekt_phase.evaluation_themes.exists?
    load_view unless @run_status == "processing"

    @breadcrumbs = statement_breadcrumbs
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

  def download
    export = ::EvaluationStatements::Export.call(@projekt_phase, params[:format])
    return head :not_found unless export

    send_data export.data, filename: export.filename, type: export.content_type, disposition: "attachment"
  end

  private

    # Left out during a run: it reads every text of the phase, and the page
    # shows only the progress until it reloads.
    def load_view
      overview
      @view = current_view

      case @view
      when "contributions"
        @pagy, ids = pagy(overview.ids, limit: CONTRIBUTIONS_PER_PAGE)
        @entries = overview.entries(ids)
      when "unassigned", "dismissed"
        statements = @view == "dismissed" ? overview.statements.dismissed : overview.unassigned
        @pagy, page = pagy(statements.order(:id), limit: STATEMENTS_PER_PAGE)
        @passages = overview.passages(page)
      end
    end

    # Before the first run there is nothing but the contributions.
    def current_view
      return "contributions" if @run_status.nil?
      return params[:view] if VIEWS.include?(params[:view])

      overview.themes.any? ? "themes" : "contributions"
    end
end
