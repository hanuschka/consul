require "rails_helper"

describe SimilarContributions::RecheckAdditionalProjektsJob do
  let(:projekt_phase) { create(:projekt_phase, :proposal_phase) }

  before do
    allow(SimilarContributions::RecheckAdditionalProjekts).to receive(:call)
  end

  it "delegates to the recheck service with the phase" do
    described_class.perform_now(projekt_phase)

    expect(SimilarContributions::RecheckAdditionalProjekts).to have_received(:call).with(projekt_phase)
  end

  it "does not rescue errors raised by the service" do
    allow(SimilarContributions::RecheckAdditionalProjekts).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(projekt_phase) }.to raise_error(StandardError, "boom")
  end

  it "is discarded when the phase can no longer be deserialized" do
    job_data = described_class.new(projekt_phase).serialize
    job_data["arguments"] = [{ "_aj_globalid" => "gid://#{GlobalID.app}/ProjektPhase::ProposalPhase/0" }]

    expect { ActiveJob::Base.execute(job_data) }.not_to raise_error

    expect(SimilarContributions::RecheckAdditionalProjekts).not_to have_received(:call)
  end
end
