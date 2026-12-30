class Polls::Questions::AnswersController < ApplicationController
  before_action :set_poll, :set_question_answer, :question
  respond_to :js

  def stats
    authorize! :stats, @poll
  end

  def results
    authorize! :results, @poll
  end

  # The window "Details" of an answer on the results page (round 14): how the people
  # who chose it answered the other questions, and who they are. The view shows each
  # part only where the poll releases it.
  def details
    raise ActiveRecord::RecordNotFound if @question.poll_id != @poll.id

    @row = @question.rows.find(params[:row_id]) if @question.matrix_question?

    @show_results = can?(:results, @poll)
    @show_stats = can?(:stats, @poll)
    authorize!(@show_stats && !@show_results ? :stats : :results, @poll)

    render :details, layout: false, formats: [:html]
  end

  private

    def set_poll
      @poll = Poll.find(params[:poll_id])
    end

    def set_question_answer
      @question_answer = Poll::Question::Answer.find(params[:id])
    end

    def question
      @question = @question_answer.question
    end
end
