class Polls::Questions::QuestionComponent < ApplicationComponent
  attr_reader :question
  delegate :auto_link_already_sanitized_html, :wysiwyg, to: :helpers #custom line

  def initialize(question:)
    @question = question
  end

  def answers_read_more_links
    safe_join(question.answers_with_read_more.map do |answer|
      link_to answer.title, "#answer_#{answer.id}"
    end, ", ")
  end

  # One grey line under the title: "Pflichtfrage" where an answer is required, and what
  # the question allows where the question shows its hint ("Hinweis anzeigen"). A bundle
  # says how many sub-questions it holds. At its end the question says whether its
  # answer is saved (state_for: the id of its answers block, see poll_feedback.js);
  # that is why the line is drawn even when it has nothing else to say.
  def hint_line(item, state_for: nil)
    parts = []
    if item.answer_mandatory?
      parts << tag.span(t("custom.polls.questions.hint.mandatory"), class: "poll-question--mandatory")
    end
    text = allowance(item)
    parts << tag.span(text, class: "poll-question--allows") if text.present?
    # A question answered only in free text says under its field whether it is saved.
    parts << state_span(state_for) if state_for.present? && !open_only?(item)
    return if parts.empty?

    tag.p(safe_join(parts), class: "poll-question--hint")
  end

  def row_hint_line(row)
    tag.p(state_span("#{dom_id(row)}_answers"), class: "poll-question--hint")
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

  private

    def state_span(state_for)
      tag.span("", class: "poll-question--state js-poll-state",
                   data: { for: state_for }, role: "status", "aria-live": "polite")
    end

    def open_only?(item)
      answers = item.question_answers.to_a
      answers.any? && answers.all?(&:open_answer)
    end

    def allowance(item)
      if item.matrix_question?
        return t("custom.polls.questions.hint.matrix_unique") unless item.max_votes > 1

        return t("custom.polls.questions.hint.matrix_multiple", count: item.max_votes)
      end

      if item.bundle_question?
        return t("custom.polls.questions.hint.bundle", count: item.nested_questions.size)
      end

      # A map cannot be answered without knowing how; that is said in any case.
      if item.vote_type == "map_points"
        return t("custom.polls.questions.hint.map", count: item.max_map_points.to_i)
      end

      votation = item.votation_type
      return unless votation&.show_hint_callout?

      case item.vote_type
      when "unique"
        t("custom.polls.questions.hint.unique")
      when "multiple"
        t("custom.polls.questions.hint.multiple", count: item.max_votes) if item.max_votes.present?
      when "multiple_with_weight"
        cap = votation.max_votes_per_answer.presence || item.max_votes
        t("custom.polls.questions.hint.weight", count: cap) if cap.present?
      when "rating_scale"
        titles = item.question_answers.map(&:title)
        t("custom.polls.questions.hint.scale", from: titles.first, to: titles.last) if titles.any?
      end
    end
end
