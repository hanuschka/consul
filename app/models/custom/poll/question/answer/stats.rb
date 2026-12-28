class Poll::Question::Answer::Stats < Poll::Stats
  alias_method :question_answer, :resource

  def initialize(question_answer, row: nil)
    super(question_answer)
    @row = row
  end

  private

    def voters
      poll = question_answer.question.poll

      @voters ||= poll.voters.where(user_id: participant_user_ids).select(:user_id)
    end

    def participant_user_ids
      scope = question_answer.question.answers.where(question_answer_id: question_answer.id)
      scope = scope.where(row_id: @row.id) if @row
      scope = scope.where.not(open_answer_text: ["", nil]) if question_answer.open_answer?

      scope.pluck(:author_id)
    end

    def recounts
      poll = question_answer.question.poll

      @recounts ||= poll.recounts
    end

    def stats_cache(key, &block)
      send "raw_#{key}".to_sym
    end
end
