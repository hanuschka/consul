class PollQuestionDetailsQuery < ApplicationQuery
  def initialize(question)
    @question = question
  end

  def participation
    ProjektPhaseStats::UserSegmentsQuery.call(Poll::Question::Stats.new(question))
  end

  def crossectional
    answers.map { |answer| crossectional_for_answer(answer) }
  end

  def crossectional_for_answer(answer, row: nil)
    if row.nil?
      return { answer: answer.title, groups: crossectional_groups(voter_ids_by_answer[answer.id] || []) }
    end

    voter_ids = question.answers.where(question_answer_id: answer.id, row_id: row.id)
      .distinct.pluck(:author_id)

    { answer: "#{row.title}: #{answer.title}", groups: crossectional_groups(voter_ids) }
  end

  private

    attr_reader :question

    def answers
      @answers ||= question.question_answers.sort_by(&:given_order)
    end

    def other_questions
      @other_questions ||= question.poll.questions
        .root_questions
        .where.not(id: question.id)
        .includes(:question_answers, :votation_type, rows: :translations)
        .to_a
    end

    def voter_ids_by_answer
      @voter_ids_by_answer ||= question.answers
        .pluck(:author_id, :question_answer_id)
        .group_by { |(_author_id, question_answer_id)| question_answer_id }
        .transform_values { |pairs| pairs.map(&:first).uniq }
    end

    def crossectional_groups(voter_ids)
      counts = counts_by_question(voter_ids)

      other_questions.flat_map do |other_question|
        if other_question.matrix_question?
          other_question.rows.map do |matrix_row|
            crossectional_group("#{other_question.title}: #{matrix_row.title}", other_question,
                                counts[[other_question.id, matrix_row.id]] || {})
          end
        else
          [crossectional_group(other_question.title, other_question, counts[[other_question.id, nil]] || {})]
        end
      end
    end

    def crossectional_group(title, other_question, question_counts)
      total = question_counts.values.sum

      rows = other_question.question_answers.sort_by(&:given_order).map do |answer|
        count = question_counts[answer.id].to_i

        {
          title: answer.title,
          count: count,
          share: total.zero? ? 0 : (count * 100.0 / total).round(1)
        }
      end

      { question: title, answers: rows }
    end

    def counts_by_question(voter_ids)
      return {} if voter_ids.empty?

      Poll::Answer
        .where(question_id: other_questions.map(&:id), author_id: voter_ids)
        .where.not(question_answer_id: nil)
        .group(:question_id, :row_id, :question_answer_id)
        .count
        .each_with_object({}) do |((question_id, row_id, question_answer_id), count), acc|
          (acc[[question_id, row_id]] ||= {})[question_answer_id] = count
        end
    end
end
