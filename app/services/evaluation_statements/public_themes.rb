# The themes of a phase as visitors may see them: approved ones, with what was
# in them when they were approved. Everything is checked against the
# contributions as they are right now, so nothing here may be cached for longer
# than a request. Whether the section is shown at all is a different question,
# see ProjektPhase#public_evaluation_themes?.
class EvaluationStatements::PublicThemes
  Theme = Data.define(:id, :title, :summary, :response, :statements_count, :people_count, :passages)

  # Enough to find one that counts at the first try in most cases.
  PROBE_SIZE = 20

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  # Whether there is anything to show, without reading every contribution.
  def any?
    return themes.any? if @themes

    statements.distinct.pluck(:evaluation_source_id).each_slice(PROBE_SIZE).any? do |source_ids|
      EvaluationStatements::Overview.new(@projekt_phase)
        .passages(statements.where(evaluation_source_id: source_ids)).any?
    end
  end

  # The largest first.
  def themes
    @themes ||= begin
      passages = overview.passages(statements.order(:id)).group_by { it.statement.evaluation_theme_id }

      @projekt_phase.evaluation_themes.where(id: passages.keys)
                    .map { theme(it, passages.fetch(it.id)) }
                    .sort_by { [-it.statements_count, it.id] }
    end
  end

  def statements_count
    themes.sum(&:statements_count)
  end

  # All contributions of the phase that count, also those without a statement.
  def contributions_count
    AiAnalytics::ClusteringCore.resources_scope(@projekt_phase).reorder(nil).count
  end

  private

    def overview
      EvaluationStatements::Overview.new(@projekt_phase)
    end

    def statements
      EvaluationStatement.kept
        .joins(:evaluation_theme)
        .merge(@projekt_phase.evaluation_themes.approved)
        .where("evaluation_statements.assigned_at <= evaluation_themes.approved_at")
        .where(evaluation_source_id: EvaluationStatements.current_sources(@projekt_phase).select(:id))
    end

    def theme(record, passages)
      Theme.new(
        id: record.id, title: record.title, summary: record.summary,
        response: (record.response if record.response_published?),
        statements_count: passages.size,
        people_count: passages.map { EvaluationStatements.person_of(it.contribution) }.uniq.size,
        passages: passages
      )
    end
end
