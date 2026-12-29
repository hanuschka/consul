# What the pages, exports and reports of a phase show: for every contribution
# whether it has been read, the statements that still fit its text, and the
# themes with their figures. Nobody marks a contribution as outdated when it is
# edited; that shows here, from its digest. Every figure is counted from the
# contributions that count right now.
class EvaluationStatements::Overview
  Entry = Data.define(:contribution, :state, :text, :title, :statements)
  # total is the sum of assigned, unassigned and dismissed. ungrouped are the
  # unassigned ones nobody has looked at yet.
  Figures = Data.define(:total, :assigned, :unassigned, :dismissed, :ungrouped)
  # new_count: statements that came in after the approval.
  ThemeEntry = Data.define(:theme, :statements_count, :people_count, :new_count)
  Passage = Data.define(:statement, :contribution, :title, :text) do
    def quote
      text[statement.start_pos...statement.end_pos]
    end

    # What stands before and after it, at most the given number of characters
    # each, cut between words.
    def context(length)
      before = text[0...statement.start_pos]
      after = text[statement.end_pos..]
      before = "… #{before.last(length).sub(/\A\S*\s+/, "")}" if before.length > length
      after = "#{after.first(length).sub(/\s+\S*\z/, "")} …" if after.length > length

      [before, after]
    end
  end

  BATCH_SIZE = 500

  # only: ids of statements. Reads just their contributions, for a change to a
  # few of them; the figures are those of the whole phase only without it.
  def initialize(projekt_phase, only: nil)
    @projekt_phase = projekt_phase
    @only = only
  end

  # The ids of all contributions, the newest first.
  def ids
    states.keys.sort.reverse
  end

  def total
    states.size
  end

  # :read, :failed, or not read yet: :unread, and :edited when the text was
  # changed since. A contribution that failed may still show older statements.
  def count(*wanted)
    states.count { |_id, state| wanted.include?(state) }
  end

  def entries(ids)
    contributions = EvaluationStatements.contributions(@projekt_phase).where(id: ids).index_by(&:id)
    sources = EvaluationStatements.sources_of(contributions.values)
      .includes(evaluation_statements: :evaluation_theme).index_by(&:source_id)

    contributions.values_at(*ids).compact.map { entry(it, sources[it.id]) }
  end

  # Every statement that fits its text, dismissed ones included.
  def statements
    EvaluationStatement.where(evaluation_source_id: people_by_source.keys)
  end

  def statements_of(theme)
    statements.kept.where(evaluation_theme: theme)
  end

  # A contribution that came from another phase may bring a theme of that phase
  # along until the next run. It counts as unassigned here.
  def unassigned
    statements.kept.where.not(id: assigned)
  end

  def figures
    @figures ||= Figures.new(
      total: statements.count, assigned: assigned.count, unassigned: unassigned.count,
      dismissed: statements.dismissed.count,
      ungrouped: unassigned.merge(EvaluationStatement.where(assigned_at: nil)).count
    )
  end

  # The largest first.
  def themes
    @themes ||= begin
      sources = assigned.group(:evaluation_theme_id, :evaluation_source_id).count
        .group_by { |(theme_id, _source_id), _count| theme_id }

      entries = @projekt_phase.evaluation_themes.includes(:approved_by, :response_author).map do |theme|
        counts = sources.fetch(theme.id, []).to_h { |(_theme_id, source_id), count| [source_id, count] }

        ThemeEntry.new(theme: theme, statements_count: counts.values.sum,
                       people_count: people_by_source.values_at(*counts.keys).uniq.size,
                       new_count: new_counts.fetch(theme.id, 0))
      end

      entries.sort_by { [-it.statements_count, it.theme.id] }
    end
  end

  # What may leave the administration.
  def approved_themes
    themes.select { it.theme.approved? && it.statements_count.positive? }
  end

  # What "Alles neu auswerten" would throw away.
  def losses
    themes = @projekt_phase.evaluation_themes

    {
      corrections: statements.corrected.count + themes.corrected.count,
      approvals: themes.approved.count,
      responses: themes.answered.count
    }
  end

  # The given statements with the words they stand for, in the given order.
  # Without those whose contribution does not count or was edited since.
  def passages(statements)
    sources = EvaluationSource.where(id: statements.map(&:evaluation_source_id)).index_by(&:id)
    contributions = EvaluationStatements.contributions(@projekt_phase)
      .where(id: sources.values.map(&:source_id)).index_by(&:id)
    texts = contributions.transform_values { EvaluationStatements::ContributionText.new(it) }
    fitting = sources.values.select { |source| texts[source.source_id]&.digest == source.text_digest }.to_set

    statements.filter_map do |statement|
      source = sources[statement.evaluation_source_id]
      contribution = contributions[source&.source_id]
      next unless contribution && fitting.include?(source)

      text = texts[contribution.id]
      Passage.new(statement: statement, contribution: contribution, title: text.title, text: text.text)
    end
  end

  private

    def states
      load_contributions unless @states
      @states
    end

    # Who wrote it, by the id of every source whose statements fit.
    def people_by_source
      load_contributions unless @people_by_source
      @people_by_source
    end

    def load_contributions
      @states = {}
      @people_by_source = {}

      contributions_in_scope.find_in_batches(batch_size: BATCH_SIZE) do |contributions|
        sources = EvaluationStatements.sources_of(contributions).index_by(&:source_id)

        contributions.each do |contribution|
          source = sources[contribution.id]
          current = current?(source, EvaluationStatements::ContributionText.new(contribution))
          @people_by_source[source.id] = EvaluationStatements.person_of(contribution) if current
          @states[contribution.id] = state(source, current)
        end
      end
    end

    def contributions_in_scope
      contributions = EvaluationStatements.contributions(@projekt_phase)
      return contributions unless @only

      sources = EvaluationSource.where(id: EvaluationStatement.where(id: @only).select(:evaluation_source_id))
      contributions.where(id: sources.select(:source_id))
    end

    def assigned
      statements.kept.where(evaluation_theme_id: @projekt_phase.evaluation_themes.select(:id))
    end

    def new_counts
      @new_counts ||= assigned.joins(:evaluation_theme)
        .where("evaluation_statements.assigned_at > evaluation_themes.approved_at")
        .group(:evaluation_theme_id).count
    end

    def entry(contribution, source)
      text = EvaluationStatements::ContributionText.new(contribution)
      current = current?(source, text)

      Entry.new(contribution: contribution, state: state(source, current), text: text.text, title: text.title,
                statements: current ? in_order(source.evaluation_statements) : [])
    end

    def current?(source, text)
      source.present? && source.text_digest == text.digest
    end

    def state(source, current)
      return :failed if source&.failed?
      return :read if current

      source&.text_digest ? :edited : :unread
    end

    def in_order(statements)
      statements.reject(&:dismissed_at).sort_by { [it.start_pos, it.end_pos, it.id] }
    end
end
