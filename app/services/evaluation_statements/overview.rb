# What the page of a phase shows: for every contribution whether it has been
# read, and the statements that still fit its text. Nobody marks a contribution
# as outdated when it is edited; that shows here, from its digest.
class EvaluationStatements::Overview
  Entry = Data.define(:contribution, :state, :text, :title, :statements)

  BATCH_SIZE = 500

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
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

  def statements_count
    states
    @statements_count ||= EvaluationStatement.kept.where(evaluation_source_id: @current_source_ids).count
  end

  def entries(ids)
    contributions = EvaluationStatements.contributions(@projekt_phase).where(id: ids).index_by(&:id)
    sources = EvaluationStatements.sources_of(contributions.values)
      .includes(:evaluation_statements).index_by(&:source_id)

    contributions.values_at(*ids).compact.map { entry(it, sources[it.id]) }
  end

  private

    def states
      @states ||= begin
        @current_source_ids = []

        EvaluationStatements.contributions(@projekt_phase).find_in_batches(batch_size: BATCH_SIZE)
          .each_with_object({}) do |contributions, states|
            sources = EvaluationStatements.sources_of(contributions).index_by(&:source_id)

            contributions.each do |contribution|
              source = sources[contribution.id]
              current = current?(source, EvaluationStatements::ContributionText.new(contribution))
              @current_source_ids << source.id if current
              states[contribution.id] = state(source, current)
            end
          end
      end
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
