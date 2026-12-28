# frozen_string_literal: true

# What the evaluation of an AI draft found: the score with one bar per criterion, the
# mandatory criterion that is not met, or that the evaluation did not come through.
class AiProposalFlow::EvaluationComponent < ApplicationComponent
  attr_reader :evaluation

  delegate :hard_failed?, :completed?, :failed_criterion, :soft_criteria, :total_score, :max_score,
           :overall_feedback, to: :evaluation

  def initialize(evaluation:)
    @evaluation = evaluation
  end

  def max_per_criterion
    AiDraftEvaluation::MAX_SCORE_PER_CRITERION
  end

  def percent(score, max)
    return 0 unless max.positive?

    (score.to_f / max * 100).round.clamp(0, 100)
  end

  # The bar of a criterion that scored low takes the colour of a notice.
  def bar_class(score)
    "-low" if score.to_i < max_per_criterion * 0.8
  end

  def criterion_name(criterion)
    criterion["name"].presence || criterion["text"]
  end
end
