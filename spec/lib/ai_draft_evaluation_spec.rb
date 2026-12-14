require "rails_helper"

describe AiDraftEvaluation do
  let(:completed) do
    { "stage" => "completed",
      "soft" => { "total_score" => 39, "overall_feedback" => "Clear.",
                  "criteria" => [{ "name" => "A", "score" => 23 }, { "name" => "B", "score" => 16 }] } }
  end

  it "reads the points of a completed evaluation" do
    evaluation = AiDraftEvaluation.new(completed)

    expect(evaluation).to be_completed
    expect(evaluation).not_to be_hard_failed
    expect(evaluation.total_score).to eq 39
    expect(evaluation.max_score).to eq 50
    expect(evaluation.soft_criteria.size).to eq 2
    expect(evaluation.overall_feedback).to eq "Clear."
  end

  it "names the mandatory criterion that is not met" do
    evaluation = AiDraftEvaluation.new("stage" => "hard_failed", "failed_criterion" => { "name" => "About the park" })

    expect(evaluation).to be_hard_failed
    expect(evaluation).not_to be_completed
    expect(evaluation.failed_criterion["name"]).to eq "About the park"
  end

  it "does not count an evaluation that failed or is missing as completed" do
    expect(AiDraftEvaluation.new("stage" => "error")).not_to be_completed
    expect(AiDraftEvaluation.new("stage" => "error")).not_to be_hard_failed
    expect(AiDraftEvaluation.new(nil)).not_to be_completed
    expect(AiDraftEvaluation.new({})).not_to be_completed
  end

  it "reads results stored before the stages were named" do
    expect(AiDraftEvaluation.new("overall_passed" => false)).to be_hard_failed
    expect(AiDraftEvaluation.new("total_score" => 12, "criteria" => [{ "name" => "A", "score" => 12 }])).to be_completed
    expect(AiDraftEvaluation.new("total_score" => 12, "criteria" => [{ "name" => "A" }]).total_score).to eq 12
  end
end
