# The themes of a phase as visitors may see them: approved ones, with what was
# in them when they were approved. Everything is checked against the
# contributions as they are right now, so what is built from it may only be
# cached under its #version. Whether the section is shown at all is a different
# question, see ProjektPhase#public_evaluation_themes?.
class EvaluationStatements::PublicThemes
  Theme = Data.define(:id, :title, :summary, :response, :statements_count, :people_count, :passages)

  # Enough to find one that counts at the first try in most cases.
  PROBE_SIZE = 20

  # A cached text must not outlive a deleted contribution by much.
  CACHE_TTL = 1.day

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

  # What the themes show of the given contributions, in the order of their texts.
  def passages_in(contributions)
    sources = EvaluationStatements.sources_in(contributions).select(:id)

    overview.passages(
      statements.where(evaluation_source_id: sources).preload(:evaluation_theme).order(:start_pos, :id)
    )
  end

  def statements_count
    figures[:statements]
  end

  def themes_count
    figures[:themes]
  end

  # Changes with everything the themes show: a contribution that is hidden,
  # withdrawn or edited, a statement that is moved or discarded, an approval, an
  # answer. Reads every contribution's stamp but no text, as #themes has to.
  def version
    @version ||= Digest::SHA256.hexdigest(
      [
        statements.order(:id).pluck(:id, :start_pos, :end_pos, :evaluation_theme_id, :evaluation_source_id),
        @projekt_phase.evaluation_themes.approved.order(:id)
                      .pluck(:id, :title, :summary, :response, :response_published_at),
        EvaluationSource.where(id: statements.select(:evaluation_source_id)).order(:id)
                        .pluck(:id, :text_digest),
        contribution_stamps
      ].to_json
    )
  end

  # All contributions of the phase that count, also those without a statement.
  def contributions_count
    contributions.count
  end

  private

    # A proposal that still lacks the support to be listed is not quoted either.
    def contributions
      scope = AiAnalytics::ClusteringCore.resources_scope(@projekt_phase).reorder(nil)
      return scope unless @projekt_phase.is_a?(ProjektPhase::ProposalPhase)

      scope.with_min_supports(@projekt_phase.option("resource.minimum_supports_to_show"))
    end

    def figures
      @figures ||= Rails.cache.fetch(["evaluation_themes_figures", @projekt_phase.id, version],
                                     expires_in: CACHE_TTL) do
        { statements: themes.sum(&:statements_count), themes: themes.size }
      end
    end

    # The author counts towards the people of a theme.
    def contribution_stamps
      klass = contributions.klass
      author = klass == ::Comment ? %w[user_id] : %w[author_id on_behalf_of]
      columns = author.map { klass.arel_table[it] }

      klass.where(id: contributions.select(:id))
           .where(id: EvaluationSource.where(id: statements.select(:evaluation_source_id)).select(:source_id))
           .joins(:translations).order(klass.translation_class.arel_table[:id])
           .pluck(klass.arel_table[:id], *columns, klass.translation_class.arel_table[:id],
                  klass.translation_class.arel_table[:updated_at])
    end

    def overview
      EvaluationStatements::Overview.new(@projekt_phase)
    end

    def statements
      EvaluationStatement.kept
        .joins(:evaluation_theme)
        .merge(@projekt_phase.evaluation_themes.approved)
        .where("evaluation_statements.assigned_at <= evaluation_themes.approved_at")
        .where(evaluation_source_id: EvaluationStatements.sources_in(contributions).select(:id))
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
