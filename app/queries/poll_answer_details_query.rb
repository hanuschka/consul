class PollAnswerDetailsQuery < ApplicationQuery
  def initialize(answer, row: nil)
    @answer = answer
    @row = row
  end

  def participation
    ProjektPhaseStats::UserSegmentsQuery.call(Poll::Question::Answer::Stats.new(@answer, row: @row))
  end

  def crossectional
    PollQuestionDetailsQuery.new(@answer.question).crossectional_for_answer(@answer, row: @row)
  end
end
