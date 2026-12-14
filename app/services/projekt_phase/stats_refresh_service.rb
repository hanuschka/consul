class ProjektPhase::StatsRefreshService
  STATS_SERVICES = {
    ProjektPhase::ProposalPhase => ProjektPhase::ProposalPhase::StatsService,
    ProjektPhase::BudgetPhase   => ProjektPhase::BudgetPhase::StatsService,
    ProjektPhase::CommentPhase  => ProjektPhase::CommentPhase::StatsService
  }.freeze

  # Boxes can upload late: the stored stats of a Mitmachbox phase stay current
  # until this many days after its end, then they are frozen. "Statistiken neu
  # erzeugen" still works afterwards.
  MITMACHBOX_REFRESH_DAYS_AFTER_END = 14
  MITMACHBOX_REFRESH_AFTER = 50.minutes

  def call
    ProjektPhase.where(type: STATS_SERVICES.keys.map(&:name))
      .includes(:projekt_phase_evaluation)
      .find_each do |phase|
      service_class = STATS_SERVICES[phase.class]
      next if service_class.blank?
      next if !refreshable?(phase)
      next if !stale?(phase)

      refresh_phase(phase, service_class)
    end

    refresh_mitmachbox_rows
  end

  private

    # The phases are read live in the admin view; the public footer and the
    # PDF use the stored stats, so this hourly run keeps them current. Only
    # rows that were completed once are refreshed (the first one is built by
    # the generation), and a failing platform leaves the old data in place.
    # Without a configured platform nothing is read: the refresh would store
    # the unlinked shape over good data.
    def refresh_mitmachbox_rows
      return unless Mitmachbox.configured?

      ProjektPhase::MitmachboxPhase
        .active
        .where.not(mitmachbox_survey_id: [nil, ""])
        .where("projekt_phases.end_date IS NULL OR projekt_phases.end_date >= ?", mitmachbox_window_start)
        .includes(:projekt_phase_evaluation)
        .find_each do |phase|
        row = phase.projekt_phase_evaluation
        next if row.blank? || !row.completed? || !mitmachbox_row_stale?(row)

        ProjektEvaluations::GeneratePhaseEvaluation.refresh_regular_stats(row)
      end
    end

    def mitmachbox_window_start
      Time.zone.today - MITMACHBOX_REFRESH_DAYS_AFTER_END
    end

    def mitmachbox_row_stale?(row)
      row.generated_at.nil? || row.generated_at < MITMACHBOX_REFRESH_AFTER.ago
    end

    def refresh_phase(phase, service_class)
      evaluation_row = phase.projekt_phase_evaluation

      if evaluation_row&.completed?
        ProjektEvaluations::GeneratePhaseEvaluation.refresh_regular_stats(evaluation_row)
      else
        service_class.new(phase).call
      end
    end

    def refreshable?(phase)
      case phase
      when ProjektPhase::BudgetPhase
        phase.budget.present?
      else
        true
      end
    end

    def stale?(phase)
      cutoff = phase.stats_refreshed_at
      return true if cutoff.nil?

      case phase
      when ProjektPhase::ProposalPhase
        phase.proposals.where("updated_at > ?", cutoff).exists?
      when ProjektPhase::BudgetPhase
        phase.budget.investments.where("updated_at > ?", cutoff).exists? ||
          budget_ballot_lines_changed?(phase, cutoff)
      when ProjektPhase::CommentPhase
        phase.comments.where("updated_at > ?", cutoff).exists? ||
          comment_participants_count(phase) != phase.stats["participants_count"].to_i
      end
    end

    def budget_ballot_lines_changed?(phase, cutoff)
      totals = BudgetBallotLineTotalsQuery.call(phase.budget.id)

      if totals.last_line_created_at.present? && totals.last_line_created_at > cutoff
        return true
      end

      totals.lines_count != phase.stats["balloting_total_votes_count"].to_i ||
        totals.weight_online != phase.stats["balloting_weighted_votes_online"].to_i ||
        totals.weight_offline != phase.stats["balloting_weighted_votes_offline"].to_i
    end

    def comment_participants_count(phase)
      phase.comments.where(hidden_at: nil).select(:user_id).distinct.count
    end
end
