# The standing so far of a poll (after the end: the result) for citizens (round 14,
# galerie/abstimmungen/ENTSCHEIDUNGEN.md). The figures are those the evaluation in the
# admin area shows (ProjektEvaluations::AggregateStatistics, handed in as phase); this
# component draws them in the look of the poll pages: a card per question, one row per
# answer, free text as quotes, and one window "Details" for all answers
# (App.PollResults fills it).
class Polls::ResultsComponent < ApplicationComponent
  attr_reader :poll, :phase

  def initialize(poll:, phase:)
    @poll = poll
    @phase = phase
  end

  def polls
    @polls ||= (phase.dig("stats", "polls") || [])
      .sort_by { |poll_data| -poll_data["id"].to_i }
      .reject { |poll_data| questions(poll_data).empty? && comments(poll_data).empty? }
  end

  def questions(poll_data)
    poll_data["questions"] || []
  end

  # The comments on the poll, as the evaluation hands them over.
  def comments(poll_data)
    (poll_data["open_text_entries"] || []).filter_map do |entry|
      text = (entry.is_a?(Hash) ? entry["body"] : entry).to_s.strip
      { "text" => text } if text.present?
    end
  end

  # People per question who answered online, for all questions in one query.
  def respondents
    @respondents ||= Poll::Answer
      .where(question_id: question_ids)
      .group(:question_id)
      .distinct
      .count(:author_id)
  end

  # What the administration wrote under a question, by the id of the question, for all
  # questions in one query. Only where there is a text.
  def descriptions
    @descriptions ||= Poll::Question.where(id: question_ids).includes(:translations)
      .each_with_object({}) do |record, texts|
        text = record.description.to_s
        texts[record.id] = text if helpers.strip_tags(text).strip.present?
      end
  end

  # "Details" at an answer: how the people who chose it answered elsewhere, and who
  # they are. Offered where the poll releases at least one of the two.
  def details?
    @details ||= can?(:results, poll) || can?(:stats, poll)
  end

  # The bundles shown as one table (CON-3628), by id, for all questions in one query.
  def matrix_ids
    @matrix_ids ||= begin
      bundle_ids = (phase.dig("stats", "polls") || []).flat_map do |poll_data|
        questions(poll_data).filter_map { |question| question["id"] if question["nested_questions"].present? }
      end

      Poll::Question.where(id: bundle_ids, matrix: true)
        .includes(nested_questions: [:translations, :votation_type,
                                    { question_answers: [:translations, :images, :documents, :videos] }])
        .select(&:show_as_matrix?)
        .to_set(&:id)
    end
  end

  private

    def question_ids
      (phase.dig("stats", "polls") || []).flat_map do |poll_data|
        questions(poll_data).flat_map do |question|
          [question["id"]] + (question["nested_questions"] || []).map { |nested| nested["id"] }
        end
      end
    end
end
