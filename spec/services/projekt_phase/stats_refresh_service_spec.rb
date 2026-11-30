require "rails_helper"

describe ProjektPhase::StatsRefreshService do
  let(:phase) { create(:proposal_phase, active: true) }
  let!(:proposal) { create(:proposal, projekt_phase: phase) }

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

  it "computes the stats of a phase that was never refreshed" do
    described_class.new.call

    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
    expect(phase.stats_refreshed_at).to be_present
  end

  it "leaves a phase alone when nothing changed since the last refresh" do
    phase.update!(stats: { "marker" => 1 }, stats_refreshed_at: 1.minute.from_now)

    described_class.new.call

    expect(phase.reload.stats).to eq("marker" => 1)
  end

  it "refreshes a phase when a proposal changed after the last refresh" do
    phase.update!(stats: { "marker" => 1 }, stats_refreshed_at: 1.hour.ago)
    proposal.update!(title: "Changed title")

    described_class.new.call

    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
    expect(phase.stats).not_to have_key("marker")
  end

  it "refreshes a comment phase when its number of commenters changed" do
    comment_phase = create(:comment_phase, active: true)
    create(:comment, commentable: comment_phase)
    comment_phase.update!(stats: { "participants_count" => 0 }, stats_refreshed_at: 1.minute.from_now)

    described_class.new.call

    expect(comment_phase.reload.stats).to include("participants_count" => 1)
  end

  it "refreshes the evaluation row of a phase whose evaluation is completed" do
    evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
    row = evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :completed,
                                                       data: { "evaluation_summary" => "Kept summary" })

    described_class.new.call

    expect(row.reload.data).to include("evaluation_summary" => "Kept summary", "phase_id" => phase.id)
    expect(row.data["full_stats"]).to be_present
    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
  end
end
