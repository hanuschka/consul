# Shared by the pages around the statements of a phase: who may open them, that
# no proxy keeps what citizens wrote, and that nobody corrects anything while a
# run is rewriting it.
module Adm::Projekts::EvaluationStatementsAccess
  extend ActiveSupport::Concern

  included do
    before_action :set_projekt_phase
    before_action :no_store
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      @projekt = @projekt_phase.projekt
      authorize @projekt_phase, :update?, policy_class: Adm::Projekts::ProjektPhasePolicy

      raise ActiveRecord::RecordNotFound unless ::EvaluationStatements.enabled_for?(@projekt_phase)
    end

    def no_store
      response.headers["Cache-Control"] = "no-store"
    end

    def refuse_during_run
      return unless ::EvaluationStatements::Run.running?(@projekt_phase)

      redirect_to statements_page, alert: t("adm.projekts.evaluation_statements.running"), status: :see_other
    end

    # Somebody else deleted it in the meantime, or it belongs to another phase.
    def redirect_gone
      redirect_to statements_page, alert: t("adm.projekts.evaluation_statements.gone"), status: :see_other
    end

    def overview
      @overview ||= ::EvaluationStatements::Overview.new(@projekt_phase)
    end

    def statements_page(**params)
      adm_projekts_phase_evaluation_statements_path(@projekt_phase, **params)
    end

    def statement_breadcrumbs(*last)
      [
        { name: @projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.evaluation.title"),
          url: evaluation_adm_projekts_phase_path(@projekt_phase, tab: "ai") },
        { name: t("adm.projekts.evaluation_statements.show.title"), url: (statements_page if last.any?) },
        *last
      ]
    end
end
