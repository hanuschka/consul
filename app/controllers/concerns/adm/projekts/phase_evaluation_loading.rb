# Loads what the evaluation page of one phase shows (the stored row, the live
# figures of the phase types that have them, the poll and budget results) into
# the instance variables of `evaluation/_phase_page`. Shared by the page below
# the project evaluation (`ProjektsController#evaluation_phase`) and the phase
# tab "Auswertung" (`PhasesController#evaluation`).
module Adm::Projekts::PhaseEvaluationLoading
  extend ActiveSupport::Concern

  private

    # Sets @evaluation, @phase_row, @projekt_phase, @active_phase_id and, when
    # the phase has a stored row with data, @selection, @poll_stats_entries,
    # @live_phase_stats and the budget ivars.
    #
    # Returns true when the phase's row is completed, whatever the status of the
    # project evaluation is: regenerating one phase creates the project
    # evaluation as pending and completes only the row. Returns false when
    # there is no row with data or it is not completed.
    #
    # With completed_only the live figures are not asked for before the row is
    # completed, for a caller that shows nothing but a waiting state then.
    def load_phase_evaluation(projekt, projekt_phase, completed_only: false)
      @projekt_phase = projekt_phase
      @active_phase_id = projekt_phase.id
      @evaluation = projekt.projekt_evaluation
      @phase_row = @evaluation&.projekt_phase_evaluations&.find_by(projekt_phase_id: projekt_phase.id)

      return false unless phase_row_with_data?(@phase_row)
      return false if completed_only && !@phase_row.completed?

      @selection = PdfServices::EvaluationPdfSelection.all(@evaluation)
      @poll_stats_entries = poll_stats_entries_for(projekt_phase)
      @live_phase_stats = live_phase_stats_for(projekt, projekt_phase)
      load_budget_results(projekt_phase)

      @phase_row.completed?
    end

    # A row whose generation has not written the phase's data yet (it only
    # exists to carry the status) has nothing to show.
    def phase_row_with_data?(row)
      row.present? && row.data.is_a?(Hash) && row.data["phase_type"].present?
    end

    def poll_stats_entries_for(projekt_phase)
      return [] unless projekt_phase.is_a?(ProjektPhase::VotingPhase)

      projekt_phase.polls.order(id: :desc).map do |poll|
        { poll: poll, stats: Poll::Stats.new(poll) }
      end
    end

    def live_phase_stats_for(projekt, projekt_phase)
      if projekt_phase.is_a?(ProjektPhase::VotingPhase)
        ProjektEvaluations::AggregateStatistics
          .new(projekt)
          .call_for_phase(projekt_phase)
          &.dig(:stats)
          &.deep_stringify_keys
      elsif projekt_phase.is_a?(ProjektPhase::MitmachboxPhase)
        mitmachbox_live_phase_stats(projekt_phase)
      end
    end

    def load_budget_results(projekt_phase)
      return unless projekt_phase.is_a?(ProjektPhase::BudgetPhase)

      budget = projekt_phase.budget

      if budget.present? && budget.finished? && budget.results_enabled?
        @budget = budget
        @heading = budget.heading
        @budget_results_investments = ::Budget::Result.new(budget, budget.heading).investments
      end
    end

    # The live figures of a Mitmachbox phase for the admin view. When the
    # platform cannot be reached, nil: the page then shows the stored data
    # without the live badge. Only the class of the error is logged.
    def mitmachbox_live_phase_stats(projekt_phase)
      return nil unless Mitmachbox.configured?

      Mitmachbox::EvaluationStats.call(projekt_phase).deep_stringify_keys
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Evaluation] Live Mitmachbox stats for phase ##{projekt_phase.id} unavailable: #{e.class}")

      nil
    end
end
