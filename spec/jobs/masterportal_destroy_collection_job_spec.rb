require "rails_helper"

describe MasterportalDestroyCollectionJob do
  let(:projekt_phase) { create(:projekt_phase) }
  let(:collection) { MasterportalCollection.create!(projekt_phase: projekt_phase, collection_id: "spielplaetze") }

  before { allow(Masterportal::DestroyCollectionService).to receive(:call) }

  it "runs on the default queue" do
    expect(described_class.new.queue_name).to eq "default"
  end

  it "destroys the collection through the service" do
    described_class.perform_now(masterportal_collection_id: collection.id)

    expect(Masterportal::DestroyCollectionService).to have_received(:call).with(masterportal_collection: collection)
  end

  it "quietly does nothing when the collection is already gone" do
    expect { described_class.perform_now(masterportal_collection_id: 0) }.not_to raise_error

    expect(Masterportal::DestroyCollectionService).not_to have_received(:call)
  end

  it "lets an error from the service reach the job runner" do
    allow(Masterportal::DestroyCollectionService).to receive(:call).and_raise(StandardError, "destroy failed")

    expect { described_class.perform_now(masterportal_collection_id: collection.id) }
      .to raise_error(StandardError, "destroy failed")
  end
end
