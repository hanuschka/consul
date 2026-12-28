load Rails.root.join("app", "models", "concerns", "questionable.rb")

module Questionable
  def max_votes
    votation_type.max_votes || question_answers.count
  end

  def find_or_initialize_user_answer(user, question_answer, row: nil)
    answer = answers.find_or_initialize_by(find_by_attributes(user, question_answer, row))

    if answer.question_answer_id != question_answer&.id
      answer.question_answer = question_answer
      answer.answer = question_answer&.title
    end

    answer
  end

  private

    def find_by_attributes(user, question_answer, row = nil)
      case vote_type
      when "unique", nil, "rating_scale"
        { author: user }
      when "multiple", "multiple_with_weight"
        { author: user, question_answer_id: question_answer&.id }
      when "matrix"
        if max_votes > 1
          { author: user, row: row, question_answer_id: question_answer&.id }
        else
          { author: user, row: row }
        end
      end
    end
end
