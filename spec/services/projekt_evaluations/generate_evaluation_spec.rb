require "rails_helper"

describe ProjektEvaluations::GenerateEvaluation do
  let(:projekt) { create(:projekt) }
  let!(:proposal_phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let!(:comment_phase) { create(:comment_phase, projekt: projekt, active: true) }

  before do
    projekt.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true)
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)
  end

  def add_participation
    proposal = create(:proposal, projekt_phase: proposal_phase)
    ActsAsVotable::Vote.create!(votable: proposal, voter: create(:user), vote_flag: true)
    create(:comment, commentable: comment_phase)
  end

  it "completes the evaluation with totals computed from the database" do
    add_participation

    evaluation = described_class.call(projekt).reload

    expect(evaluation).to be_completed
    expect(evaluation.generated_at).to be_present
    expect(evaluation.data["totals"]).to eq(
      "total_participants" => 2,
      "total_contributions" => 2,
      "total_supports" => 1,
      "phases_count" => 2
    )
  end

  it "does not count the commenters of a comment phase as participants" do
    create(:comment, commentable: comment_phase)

    evaluation = described_class.call(projekt).reload

    expect(evaluation.data["totals"]).to include("total_participants" => 0, "total_contributions" => 1)
  end

  it "keeps one completed row for each evaluated phase type only" do
    add_participation

    evaluation = described_class.call(projekt).reload

    expect(evaluation.projekt_phase_evaluations.map(&:projekt_phase))
      .to contain_exactly(proposal_phase, comment_phase)
    expect(evaluation.projekt_phase_evaluations).to all(be_completed)
  end

  it "stores the report settings and the selected questions" do
    question = ProjektPhaseStatQuestion.create!(projekt_phase: proposal_phase, question: "What matters most?",
                                                answer: "Shade", status: :completed)
    ProjektPhaseStatQuestion.create!(projekt_phase: proposal_phase, question: "Still running", status: :pending)
    open_ids = ProjektPhaseStatQuestion.pluck(:id)

    evaluation = described_class.call(projekt, selected_question_ids: open_ids).reload

    expect(evaluation.selected_question_ids).to match_array(open_ids)
    expect(evaluation.data["selected_questions"]).to eq([
      { "id" => question.id, "phase_id" => proposal_phase.id, "question" => "What matters most?", "answer" => "Shade" }
    ])
    expect(evaluation.data["report_settings"].keys).to contain_exactly("open_phases", "polls_count", "tags", "sdg_goals")
  end

  it "keeps the AI texts of the previous run when no AI is available" do
    projekt.create_projekt_evaluation!(
      status: :completed,
      data: { ai_project_summary: "Old summary", project_content_summary: "Old content" }
    )

    evaluation = described_class.call(projekt).reload

    expect(evaluation.data).to include(
      "ai_project_summary" => "Old summary",
      "project_content_summary" => "Old content"
    )
    expect(ProjektEvaluation.count).to eq 1
  end

  it "stores fresh AI texts when AI is available" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:call)
    allow(ProjektEvaluations::GenerateAiProjectSummary).to receive(:call).and_return("Fresh summary")
    allow(ProjektEvaluations::GenerateProjectContentSummary).to receive(:call).and_raise(StandardError, "LLM down")

    evaluation = described_class.call(projekt).reload

    expect(evaluation).to be_completed
    expect(evaluation.data).to include("ai_project_summary" => "Fresh summary", "project_content_summary" => nil)
  end

  it "completes the evaluation when one phase fails" do
    allow(ProjektPhaseStats::FullStatsCollector).to receive(:call).and_raise(StandardError, "broken phase")

    evaluation = described_class.call(projekt).reload

    expect(evaluation).to be_completed
    expect(evaluation.projekt_phase_evaluations).to all(be_failed)
  end

  it "marks the evaluation and its unfinished rows as failed when the totals cannot be computed" do
    allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:call)
    allow(ProjektEvaluations::AggregateStatistics).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.call(projekt) }.to raise_error(StandardError, "boom")

    evaluation = projekt.reload.projekt_evaluation
    expect(evaluation).to be_failed
    expect(evaluation.projekt_phase_evaluations).to all(be_failed)
  end
end
