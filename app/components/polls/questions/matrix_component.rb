# The table of a matrix question: one row per item, the same answers as columns.
# Drawn for a matrix of its own and for a matrix inside a bundle.
class Polls::Questions::MatrixComponent < ApplicationComponent
  attr_reader :question

  def initialize(question)
    @question = question
  end

  def row_hint_line(row)
    tag.p(tag.span("", class: "poll-question--state js-poll-state",
                       data: { for: "#{dom_id(row)}_answers" }, role: "status", "aria-live": "polite"),
          class: "poll-question--hint")
  end

  def matrix_columns
    @matrix_columns ||= question.question_answers.map(&:title)
  end

  def matrix_table(&block)
    rows = capture(&block)

    head = tag.div(safe_join([tag.span(class: "dt-matrix--corner")] +
                             matrix_columns.map { |title| tag.span(title, class: "dt-matrix--column") }),
                   class: "dt-matrix--head", "aria-hidden": true)

    classes = ["dt-matrix", "js-poll-matrix"]
    classes << "-stacked" if matrix_columns.size >= Poll::Question::MATRIX_STACKED_FROM
    # In the table "Gespeichert" is not written beside the row (the row would change its
    # height); a screen reader hears it from this line, see poll_feedback.js.
    live = tag.span("", class: "dt-matrix--live js-matrix-live", role: "status", "aria-live": "polite")

    tag.div(safe_join([head, rows, live]), class: classes,
                                     style: "--dt-matrix-columns: #{matrix_columns.size}",
                                     data: { max: question.max_votes })
  end
end
