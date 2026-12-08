require "rails_helper"

describe SimilarContributions::RecordGroupJob do
  let(:proposal) { create(:proposal) }
  let(:other_proposal) { create(:proposal) }
  let(:fresh_matches) do
    [SimilarContributions::Ranking::Match.new(resource: other_proposal, relevance: 70, reason: "fresh")]
  end
  let(:stored_matches) do
    [SimilarContributions::Ranking::Match.new(resource: other_proposal, relevance: 90, reason: "stored")]
  end
  let(:additional_matches) { [:additional] }

  before do
    allow(SimilarContributions::FindForPhase).to receive(:call).and_return(fresh_matches)
    allow(SimilarContributions::StoredMatches).to receive(:call).and_return(stored_matches)
    allow(SimilarContributions::FindForAdditionalProjekts).to receive(:call).and_return(additional_matches)
    allow(SimilarContributions::RecordGroup).to receive(:call)
    allow(SimilarContributions::RecordReferences).to receive(:call)
  end

  context "when no check ran for the resource" do
    it "searches again and records the group from the fresh matches" do
      described_class.perform_now(proposal)

      expect(SimilarContributions::FindForPhase).to have_received(:call).with(proposal)
      expect(SimilarContributions::StoredMatches).not_to have_received(:call)
      expect(SimilarContributions::RecordGroup).to have_received(:call).with(proposal, fresh_matches)
    end
  end

  context "when the check completed" do
    before { proposal.update_columns(similar_contributions_check_status: "completed") }

    it "records the group from the stored matches without searching again" do
      described_class.perform_now(proposal)

      expect(SimilarContributions::StoredMatches).to have_received(:call).with(proposal)
      expect(SimilarContributions::FindForPhase).not_to have_received(:call)
      expect(SimilarContributions::RecordGroup).to have_received(:call).with(proposal, stored_matches)
    end
  end

  context "when the check failed" do
    before { proposal.update_columns(similar_contributions_check_status: "failed") }

    it "records the group from the stored matches without searching again" do
      described_class.perform_now(proposal)

      expect(SimilarContributions::StoredMatches).to have_received(:call).with(proposal)
      expect(SimilarContributions::FindForPhase).not_to have_received(:call)
    end
  end

  context "when the check is still processing" do
    before { proposal.update_columns(similar_contributions_check_status: "processing") }

    it "searches again" do
      described_class.perform_now(proposal)

      expect(SimilarContributions::FindForPhase).to have_received(:call).with(proposal)
      expect(SimilarContributions::StoredMatches).not_to have_received(:call)
    end
  end

  it "records the group before the references of the additional projekts" do
    expect(SimilarContributions::RecordGroup).to receive(:call).with(proposal, fresh_matches).ordered
    expect(SimilarContributions::RecordReferences).to receive(:call).with(proposal, additional_matches).ordered

    described_class.perform_now(proposal)
  end

  it "does not rescue errors and skips the references when recording the group fails" do
    allow(SimilarContributions::RecordGroup).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(proposal) }.to raise_error(StandardError, "boom")

    expect(SimilarContributions::RecordReferences).not_to have_received(:call)
  end

  it "does not rescue errors raised while searching" do
    allow(SimilarContributions::FindForPhase).to receive(:call).and_raise(StandardError, "search boom")

    expect { described_class.perform_now(proposal) }.to raise_error(StandardError, "search boom")

    expect(SimilarContributions::RecordGroup).not_to have_received(:call)
  end

  it "is discarded when the resource can no longer be deserialized" do
    job_data = described_class.new(proposal).serialize
    job_data["arguments"] = [{ "_aj_globalid" => "gid://#{GlobalID.app}/Proposal/0" }]

    expect { ActiveJob::Base.execute(job_data) }.not_to raise_error

    expect(SimilarContributions::RecordGroup).not_to have_received(:call)
  end
end
