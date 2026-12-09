require "rails_helper"

describe SimilarContributions::CheckJob do
  let(:proposal) { create(:proposal) }
  let(:other_proposal) { create(:proposal) }

  it "stores the serialized matches and marks the check as completed" do
    match = SimilarContributions::Ranking::Match.new(resource: other_proposal, relevance: 80, reason: "same topic")
    allow(SimilarContributions::FindForPhase).to receive(:call).with(proposal).and_return([match])

    described_class.perform_now(proposal)

    proposal.reload
    expect(proposal.similar_contributions_matches).to eq(
      [{ "id" => other_proposal.id, "relevance" => 80, "reason" => "same topic" }]
    )
    expect(proposal.similar_contributions_check_status).to eq "completed"
  end

  it "stores an empty result as completed" do
    allow(SimilarContributions::FindForPhase).to receive(:call).and_return([])

    described_class.perform_now(proposal)

    proposal.reload
    expect(proposal.similar_contributions_matches).to eq []
    expect(proposal.similar_contributions_check_status).to eq "completed"
  end

  it "marks the check as failed and re-raises when the search fails" do
    allow(SimilarContributions::FindForPhase).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(proposal) }.to raise_error(StandardError, "boom")

    proposal.reload
    expect(proposal.similar_contributions_check_status).to eq "failed"
    expect(proposal.similar_contributions_matches).to be_nil
  end

  it "is discarded when the resource can no longer be deserialized" do
    allow(SimilarContributions::FindForPhase).to receive(:call)
    job_data = described_class.new(proposal).serialize
    job_data["arguments"] = [{ "_aj_globalid" => "gid://#{GlobalID.app}/Proposal/0" }]

    expect { ActiveJob::Base.execute(job_data) }.not_to raise_error

    expect(SimilarContributions::FindForPhase).not_to have_received(:call)
  end
end
