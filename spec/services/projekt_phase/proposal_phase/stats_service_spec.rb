require "rails_helper"

describe ProjektPhase::ProposalPhase::StatsService do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:proposal) { create(:proposal, projekt_phase: phase) }

  before do
    ActsAsVotable::Vote.create!(votable: proposal, voter: create(:user), vote_flag: true)
    ActsAsVotable::Vote.create!(votable: proposal, voter: create(:user), vote_flag: true)
                       .update_column(:conditional, true)
    create(:comment, commentable: proposal)
  end

  it "stores the counts on the phase, conditional supports included" do
    described_class.new(phase).call

    phase.reload
    expect(phase.stats).to include(
      "total_unique_participants_count" => 4,
      "visible_proposals_count" => 1,
      "proposal_authors_count" => 1,
      "unique_supporters_count" => 2,
      "online_votes_count" => 2,
      "offline_votes_count" => 0,
      "total_votes_count" => 2,
      "visible_comments_count" => 1
    )
    expect(phase.stats.keys).to include("participants_by_age", "participants_by_geozone")
    expect(phase.stats_refreshed_at).to be_present
  end

  it "leaves out a proposal waiting for admin acceptance, with its author, supports and comments" do
    pending_proposal = create(:proposal, projekt_phase: phase, admin_accepted: false)
    ActsAsVotable::Vote.create!(votable: pending_proposal, voter: create(:user), vote_flag: true)
    create(:comment, commentable: pending_proposal)

    described_class.new(phase).call

    expect(phase.reload.stats).to include(
      "total_unique_participants_count" => 4,
      "visible_proposals_count" => 1,
      "unique_supporters_count" => 2,
      "visible_comments_count" => 1
    )
  end

  it "counts more supports than the projekt evaluation, which leaves conditional supports out" do
    described_class.new(phase).call

    evaluation_stats = ProjektEvaluations::AggregateStatistics.new(phase.projekt).call_for_phase(phase)[:stats]

    expect(phase.reload.stats["online_votes_count"]).to eq 2
    expect(evaluation_stats).to include(online_votes_count: 1, unique_supporters_count: 1)
  end
end
