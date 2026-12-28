# One question on the results page of a poll, and in the window "Details" (round 14):
# the title, a line that says how many answered, and one row per answer, the same for
# single choice, several answers, points and scales. A question that only takes free
# text shows the texts as quotes, a map question the map, a bundle its questions.
#
# question is the hash ProjektEvaluations::AggregateStatistics builds; level says where
# it stands: :card on the page, :plain in the window, :nested inside a bundle.
class Polls::ResultQuestionComponent < ApplicationComponent
  attr_reader :question, :respondents, :poll_id, :details, :level, :heading, :descriptions, :matrix

  # descriptions: the texts under the questions by question id (the results page hands
  # them in, the window "Details" does not). matrix: the bundle is shown as one table
  # (CON-3628); its rows keep their bars for narrow screens.
  def initialize(question:, respondents:, poll_id:, details: false, level: :card, heading: 2,
                 descriptions: {}, matrix: false)
    @question = question
    @respondents = respondents
    @poll_id = poll_id
    @details = details
    @level = level
    @heading = heading
    @descriptions = descriptions
    @matrix = matrix
  end

  def matrix_component
    return unless matrix && bundle?

    @matrix_component ||= Polls::ResultMatrixComponent.new(question: question, respondents: respondents,
                                                           poll_id: poll_id, details: details)
  end

  def matrix_table?
    matrix_component&.render? || false
  end

  def description_tag
    text = descriptions[question["id"]]
    return if text.blank?

    tag.div(helpers.auto_link_already_sanitized_html(AdminWYSIWYGSanitizer.new.sanitize(text)),
            class: "dt-result-card--text")
  end

  def nested
    question["nested_questions"] || []
  end

  def bundle?
    nested.any?
  end

  def map?
    question["vote_type"] == "map_points"
  end

  def figures
    @figures ||= Polls::ResultFigures.new(question, respondents: respondents[question["id"]])
  end

  def wrapper_class
    level == :card ? "dt-result-card" : "dt-result-sub"
  end

  def title_tag
    content_tag "h#{heading}", question["title"],
                class: level == :card ? "dt-result-card--title" : "dt-result-sub--title"
  end

  # How many answered, in the words of the kind of question.
  def sub_line
    return t("custom.polls.detail.figures.none") if figures.total.zero?

    parts = if figures.points?
              [(people_text if figures.people.positive?), count_text("points_given", figures.total)]
            elsif figures.multiple?
              [people_text, count_text("mentions", figures.total)]
            elsif figures.scale?
              [count_text("answers", figures.total), average_text]
            else
              [count_text("answers", figures.total)]
            end

    parts.compact.join(" · ")
  end

  # Percent first and the votes after it; with points the points first and their share.
  def figure(row)
    share = number_to_percentage(row.share, precision: 0)

    if figures.points?
      safe_join([tag.strong(count_text("points", row.count)), " ", tag.small("· #{share}")])
    else
      votes = safe_join(["· ", tag.span(number_with_delimiter(row.count), "aria-hidden": true),
                         tag.span(count_text("votes", row.count), class: "show-for-sr")])
      safe_join([tag.strong(share), " ", tag.small(votes)])
    end
  end

  def result_rows
    figures.rows.map do |row|
      Polls::ResultRowsComponent::Row.new(label: row.title, count: row.count, share: row.share,
                                          lead: row.lead, figure: figure(row), action: details_action(row))
    end
  end

  def details_for?(row)
    details && row.id.present? && row.count.positive?
  end

  # The button "Details" after the figure; without votes there is nothing to show, and a
  # blank of the same width keeps the figures in one column.
  def details_action(row)
    if details_for?(row)
      tag.button(t("custom.polls.detail.figures.details"),
                 type: "button", class: "dt-answer-more dt-result-row--details js-result-details",
                 data: { url: details_poll_question_answer_path(poll_id, row.id, row_id: question["row_id"]),
                         title: details_title(row) },
                 aria: { label: t("custom.polls.detail.figures.details_for", answer: row.title) })
    elsif details
      tag.span(t("custom.polls.detail.figures.details"),
               class: "dt-answer-more dt-result-row--details -blank", "aria-hidden": true)
    end
  end

  def details_title(row)
    "#{row.title} · #{count_text(figures.points? ? "points" : "votes", row.count)}"
  end

  # The map of a map question, with the points set so far.
  def map_record
    @map_record ||= Poll::Question.find_by(id: question["id"])
  end

  def map_collection
    @map_collection ||= Polls::MapPointsFeatureCollection.new(map_record)
  end

  def map_features
    @map_features ||= map_collection.call
  end

  def map_sub_line
    pins = map_features["features"].size
    return t("custom.polls.detail.figures.map_none") if pins.zero?

    people = respondents[question["id"]].to_i
    return count_text("map_pins", pins) if people.zero?

    t("custom.polls.detail.figures.map",
      pins: count_text("map_pins", pins), people: count_text("map_people", people))
  end

  private

    def count_text(key, count)
      t("custom.polls.detail.figures.#{key}", count: count)
    end

    def people_text
      count_text("people", figures.people)
    end

    def average_text
      return nil if figures.average.blank?

      value = number_with_precision(figures.average, precision: 1,
                                    separator: t("custom.polls.detail.figures.decimal_mark"))
      t("custom.polls.detail.figures.average", value: value)
    end
end
