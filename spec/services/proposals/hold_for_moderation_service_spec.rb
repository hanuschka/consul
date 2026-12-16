require "rails_helper"

describe Proposals::HoldForModerationService do
  include ActiveJob::TestHelper

  let(:projekt_phase) { create(:proposal_phase) }
  let(:proposal) { create(:proposal, projekt_phase: projekt_phase, published_at: nil) }

  it "keeps a proposal of a moderated phase pending without reporting a decision to its author" do
    projekt_phase.settings
      .find_or_initialize_by(key: "feature.general.require_admin_acceptance")
      .update!(value: "active")
    allow(Whatsapp).to receive(:enabled?).and_return(true)

    expect do
      described_class.call(proposal)
      proposal.publish
    end.not_to have_enqueued_job(Whatsapp::NotifyProposalStatusJob)

    expect(proposal.reload.admin_accepted).to be(false)
  end

  it "leaves a proposal of a phase without moderation accepted" do
    described_class.call(proposal)

    expect(proposal.reload.admin_accepted).to be(true)
  end
end
