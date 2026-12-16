load Rails.root.join("app", "controllers", "polls", "answers_controller.rb")

class Polls::AnswersController < ApplicationController
  include GuestUsers

  def destroy
    @row = @answer.row
    updated_weight = params["answer_weight_poll_answer_#{@answer.id}"].to_i

    if @question.vote_type == "multiple_with_weight" &&
         updated_weight > 0 &&
         params[:button] != "remove_answer"
      answer = @question.find_or_initialize_user_answer(current_user, @answer.question_answer)
      answer.answer_weight = updated_weight

      begin
        answer.save_and_record_voter_participation
      rescue ActiveRecord::RecordInvalid
        @answer.reload
      end

    else
      @answer.destroy_and_remove_voter_participation
      @answer_updated = "unanswered" #custom line

    end

    render "polls/questions/answers"
  end
end
