require "rails_helper"

describe ProjektEvaluations::GeneratePhaseEvaluation do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :processing) }
  let(:row) { evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :processing) }

  before do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)
    create(:proposal, projekt_phase: phase, title: "More trees on the square")
  end

  def stub_ai_texts
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    allow(AiAnalytics::ProjektPhaseStatsRefresh).to receive(:perform_now)
    allow(ProjektEvaluations::GenerateProposalPhaseSummary).to receive(:call).and_return("Phase summary")
    allow(ProjektEvaluations::GeneratePhaseShortSummary).to receive(:call).and_return("Short summary")
    allow(ProjektEvaluations::GeneratePhaseKeyFindings).to receive(:new).and_return(
      instance_double(ProjektEvaluations::GeneratePhaseKeyFindings,
                      call: ["Shade matters"], themes: [{ id: 7, title: "Shade" }])
    )
  end

  it "completes the row with the phase stats and the full stats" do
    described_class.call(row)

    row.reload
    expect(row).to be_completed
    expect(row.generated_at).to be_present
    expect(row.data).to include("phase_id" => phase.id, "phase_type" => "ProjektPhase::ProposalPhase")
    expect(row.data["stats"]).to include("proposals_count" => 1)
    expect(row.data["stats"]["top_proposals"].first).to include("title" => "More trees on the square", "rank" => 1)
    expect(row.data["full_stats"].keys)
      .to contain_exactly("label_sentiment", "timeline", "user_segments", "heatmap", "participations")
    expect(row.data["regular_generated_at"]).to be_present
    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
  end

  it "keeps the AI texts of the previous run when no AI is available" do
    row.update!(data: { evaluation_summary: "Old summary", key_findings: ["Old finding"],
                        key_findings_themes: [{ id: 7, title: "Shade" }] })

    described_class.call(row)

    expect(row.reload.data).to include("evaluation_summary" => "Old summary",
                                       "key_findings" => ["Old finding"],
                                       "key_findings_themes" => [{ "id" => 7, "title" => "Shade" }])
  end

  it "adds the AI texts when AI is available" do
    stub_ai_texts

    described_class.call(row)

    expect(row.reload.data).to include(
      "evaluation_summary" => "Phase summary",
      "short_summary" => "Short summary",
      "key_findings" => ["Shade matters"],
      "key_findings_themes" => [{ "id" => 7, "title" => "Shade" }]
    )
    expect(row.data["ai_generated_at"]).to be_present
  end

  it "replaces only the stats when the regular stats are regenerated" do
    row.update!(status: :completed, data: { evaluation_summary: "Kept summary", stats: { proposals_count: 0 } })

    described_class.regenerate_regular_stats(row)

    expect(row.reload.data).to include("evaluation_summary" => "Kept summary")
    expect(row.data["stats"]).to include("proposals_count" => 1)
  end

  it "leaves the row unchanged when the AI stats are regenerated without AI" do
    row.update!(status: :completed, data: { "stats" => { "proposals_count" => 0 } })

    described_class.regenerate_ai_stats(row)

    expect(row.reload).to be_completed
    expect(row.data).to eq("stats" => { "proposals_count" => 0 })
  end

  it "removes the row of a phase type that is not evaluated" do
    question_phase = projekt.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true)
    other_row = evaluation.projekt_phase_evaluations.create!(projekt_phase: question_phase)

    expect(described_class.call(other_row)).to be_nil
    expect(ProjektPhaseEvaluation.exists?(other_row.id)).to be false
  end

  it "marks the row as failed and raises when the stats cannot be built" do
    allow(ProjektPhaseStats::FullStatsCollector).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.call(row) }.to raise_error(StandardError, "boom")
    expect(row.reload).to be_failed
  end
end
