require "rails_helper"

describe "votes:reset_hot_score" do
  let(:task) { Rake::Task["votes:reset_hot_score"] }

  before { task.reenable }

  it "recalculates the hot score of every proposal and touches it" do
    proposal = create(:proposal)
    proposal.vote_by(voter: create(:user), vote: "yes")
    proposal.update_columns(hot_score: 0, updated_at: 2.days.ago)

    expect { task.invoke }.to output(/Task finished/).to_stdout

    proposal.reload
    expect(proposal.hot_score).not_to eq(0)
    expect(proposal.hot_score).to eq(proposal.calculate_hot_score)
    expect(proposal.updated_at).to be > 1.hour.ago
  end
end
