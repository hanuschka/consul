require "rails_helper"

describe MasterportalCollectionTaxonomySyncJob do
  let(:projekt_phase) { create(:proposal_phase) }

  before { allow(Masterportal::CollectionTaxonomySyncService).to receive(:call) }

  it "runs on the default queue" do
    expect(described_class.new.queue_name).to eq "default"
  end

  it "syncs the taxonomy of the phase" do
    described_class.perform_now(projekt_phase_id: projekt_phase.id)

    expect(Masterportal::CollectionTaxonomySyncService).to have_received(:call).with(projekt_phase: projekt_phase)
  end

  it "quietly does nothing when the phase has been deleted in the meantime" do
    expect { described_class.perform_now(projekt_phase_id: 0) }.not_to raise_error

    expect(Masterportal::CollectionTaxonomySyncService).not_to have_received(:call)
  end

  it "lets an error from the service reach the job runner" do
    allow(Masterportal::CollectionTaxonomySyncService).to receive(:call).and_raise(StandardError, "sync failed")

    expect { described_class.perform_now(projekt_phase_id: projekt_phase.id) }
      .to raise_error(StandardError, "sync failed")
  end
end
