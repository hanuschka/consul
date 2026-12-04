# How the people who chose one answer answered the other questions of the poll (the
# window "Details" on the results page, round 14). The questions come in the shape
# ProjektEvaluations::AggregateStatistics gives them, so the window draws them with the
# same rows as the page (Polls::ResultQuestionComponent).
#
# Votes counted at a polling station carry no person and are left out, as in the
# window of the old design.
class Polls::AnswerCrossFigures
  attr_reader :question_answer, :poll

  def initialize(question_answer)
    @question_answer = question_answer
    @poll = question_answer.question.poll
  end

  def questions
    @questions ||= root_questions.filter_map { |question| question_data(question) }
  end

  # People per question, among those who chose the answer.
  def respondents
    @respondents ||= answers_scope.group(:question_id).distinct.count(:author_id)
  end

  private

    def author_ids
      @author_ids ||= begin
        scope = Poll::Answer.where(question_answer_id: question_answer.id)
        scope = scope.where.not(open_answer_text: [nil, ""]) if question_answer.open_answer?
        scope.where.not(author_id: nil).select(:author_id)
      end
    end

    def root_questions
      poll.questions
        .root_questions
        .includes(
          :translations, :votation_type, :question_answers,
          nested_questions: [:translations, :votation_type, :question_answers]
        )
        .order(:given_order)
        .to_a
    end

    def question_ids
      @question_ids ||= poll.question_ids - [question_answer.question_id]
    end

    def answers_scope
      Poll::Answer.where(question_id: question_ids, author_id: author_ids)
    end

    def weighted
      @weighted ||= answers_scope
        .where.not(question_answer_id: nil)
        .group(:question_answer_id)
        .sum(:answer_weight)
    end

    def open_texts
      @open_texts ||= begin
        show_name = poll.show_open_answer_author_name?
        scope = answers_scope.where.not(open_answer_text: [nil, ""]).order(created_at: :asc)
        scope = scope.includes(:author) if show_name

        scope
          .reject { |record| record.open_answer_text.to_s.strip.blank? }
          .group_by(&:question_answer_id)
          .transform_values do |records|
            records.map do |record|
              {
                "text" => record.open_answer_text,
                "author_name" => show_name ? record.author&.username : nil,
                "created_at" => record.created_at&.iso8601
              }
            end
          end
      end
    end

    def question_data(question)
      return nil if question.id == question_answer.question_id

      vote_type = question.votation_type&.vote_type
      return nil if vote_type == "map_points"

      nested = question.nested_questions.filter_map { |nested_question| question_data(nested_question) }
      answers = question.question_answers.map { |answer| answer_data(answer) }
      return nil if nested.empty? && answers.empty?

      data = {
        "id" => question.id,
        "title" => question.title,
        "vote_type" => vote_type,
        "answers" => answers,
        "average" => average(vote_type, answers)
      }
      data["nested_questions"] = nested if nested.any?
      data
    end

    def answer_data(answer)
      data = { "id" => answer.id, "title" => answer.title }

      if answer.open_answer?
        data["open_texts"] = open_texts[answer.id] || []
        data["count"] = data["open_texts"].size
      else
        data["count"] = weighted[answer.id].to_i
      end

      data
    end

    def average(vote_type, answers)
      return nil if vote_type != "rating_scale"

      total = answers.sum { |answer| answer["count"] }
      return nil if total.zero?

      (answers.each_with_index.sum { |answer, index| (index + 1) * answer["count"] }.to_f / total).round(2)
    end
end
