# frozen_string_literal: true

# What the stored evaluation of an AI draft says (ai_evaluation_result, written by
# ProposalAiDraft::EvaluateTwoTierService). The page of the evaluation shows it, and the
# flow asks it whether the draft may be handed in.
class AiDraftEvaluation
  MAX_SCORE_PER_CRITERION = 25

  STAGE_HARD_FAILED = "hard_failed"
  STAGE_COMPLETED = "completed"
  STAGE_ERROR = "error"

  def initialize(result)
    @result = result.presence || {}
  end

  def stage
    @result["stage"].presence || legacy_stage
  end

  # A draft without an evaluation has not completed one.
  def completed?
    @result.present? && stage == STAGE_COMPLETED
  end

  def hard_failed?
    stage == STAGE_HARD_FAILED
  end

  def failed_criterion
    @result["failed_criterion"] || {}
  end

  def soft_criteria
    Array(@result.dig("soft", "criteria") || @result["criteria"])
  end

  def total_score
    (@result.dig("soft", "total_score") || @result["total_score"]).to_i
  end

  def max_score
    soft_criteria.size * MAX_SCORE_PER_CRITERION
  end

  def overall_feedback
    @result.dig("soft", "overall_feedback") || @result["overall_feedback"]
  end

  private

    # Results stored before the stages were named.
    def legacy_stage
      return STAGE_HARD_FAILED if @result["overall_passed"] == false

      STAGE_COMPLETED
    end
end
