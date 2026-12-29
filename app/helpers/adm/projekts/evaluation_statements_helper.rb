module Adm::Projekts::EvaluationStatementsHelper
  EVALUATION_STATEMENT_KIND_STYLES = {
    "problem" => :danger,
    "solution" => :success,
    "concern" => :warning,
    "information" => :info
  }.freeze

  EVALUATION_STATEMENT_STATE_STYLES = { failed: :danger, edited: :warning, unread: :info }.freeze

  # The text with the passage of every statement marked and numbered in the
  # order of the list. Statements may share a passage or overlap, so the text is
  # cut wherever one starts or ends, and a piece carries all of its numbers.
  def evaluation_statements_text(text, statements)
    cuts = [0, text.length, *statements.flat_map { [it.start_pos, it.end_pos] }].uniq.sort

    safe_join(cuts.each_cons(2).map do |from, to|
      piece = text[from...to]
      numbers = (1..statements.size).select do |number|
        statements[number - 1].start_pos <= from && statements[number - 1].end_pos >= to
      end

      piece.blank? || numbers.empty? ? piece : evaluation_statement_mark(piece, numbers)
    end)
  end

  def evaluation_statements_contribution_path(contribution)
    return comment_path(contribution) if contribution.is_a?(::Comment)

    similar_contributions_backend_path_for(contribution)
  end

  def evaluation_statement_kind_badge(statement)
    kern_badge(t("adm.projekts.evaluation_statements.kinds.#{statement.kind}"),
               style: EVALUATION_STATEMENT_KIND_STYLES.fetch(statement.kind), size: :small)
  end

  # Nil for a contribution that has been read, which is the normal case.
  def evaluation_statements_state_badge(state)
    style = EVALUATION_STATEMENT_STATE_STYLES[state]

    kern_badge(t("adm.projekts.evaluation_statements.states.#{state}"), style: style, size: :small) if style
  end

  private

    def evaluation_statement_mark(piece, numbers)
      list = numbers.join(", ")

      tag.mark(class: "adm-statement-mark") do
        safe_join([
          piece,
          tag.sup(list, class: "adm-statement-mark__number", aria: { hidden: true }),
          tag.span(" (#{t("adm.projekts.evaluation_statements.mark", count: numbers.size, numbers: list)})",
                   class: "kern-sr-only")
        ])
      end
    end
end
