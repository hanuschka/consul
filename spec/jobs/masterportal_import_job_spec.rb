require "rails_helper"

describe MasterportalImportJob do
  let(:projekt_phase) { create(:proposal_phase) }
  let(:user) { create(:user) }

  before { allow(Masterportal::ImportService).to receive(:call) }

  it "runs on the default queue" do
    expect(described_class.new.queue_name).to eq "default"
  end

  it "hands the phase and the import options to the import service" do
    described_class.perform_now(
      projekt_phase_id: projekt_phase.id,
      endpoint_url: "https://geo.example.org/ogc",
      collection_ids: %w[spielplaetze],
      uploaded_collection_ids: [7],
      create_domain_records: true,
      triggered_by_user_id: user.id
    )

    expect(Masterportal::ImportService).to have_received(:call).with(
      projekt_phase: projekt_phase,
      endpoint_url: "https://geo.example.org/ogc",
      collection_ids: %w[spielplaetze],
      uploaded_collection_ids: [7],
      create_domain_records: true,
      triggered_by_user: user
    )
  end

  it "defaults to no endpoint, no collections and no triggering user" do
    described_class.perform_now(projekt_phase_id: projekt_phase.id, create_domain_records: false)

    expect(Masterportal::ImportService).to have_received(:call).with(
      projekt_phase: projekt_phase,
      endpoint_url: nil,
      collection_ids: [],
      uploaded_collection_ids: [],
      create_domain_records: false,
      triggered_by_user: nil
    )
  end

  it "treats a blank triggering user id as no user" do
    described_class.perform_now(projekt_phase_id: projekt_phase.id, create_domain_records: false, triggered_by_user_id: "")

    expect(Masterportal::ImportService).to have_received(:call).with(hash_including(triggered_by_user: nil))
  end

  it "fails for an unknown projekt phase without starting an import" do
    expect { described_class.perform_now(projekt_phase_id: 0, create_domain_records: false) }
      .to raise_error(ActiveRecord::RecordNotFound)

    expect(Masterportal::ImportService).not_to have_received(:call)
  end

  it "fails for an unknown triggering user without starting an import" do
    expect do
      described_class.perform_now(projekt_phase_id: projekt_phase.id, create_domain_records: false, triggered_by_user_id: 0)
    end.to raise_error(ActiveRecord::RecordNotFound)

    expect(Masterportal::ImportService).not_to have_received(:call)
  end

  it "lets an import error reach the job runner" do
    allow(Masterportal::ImportService).to receive(:call).and_raise(StandardError, "geoserver down")

    expect { described_class.perform_now(projekt_phase_id: projekt_phase.id, create_domain_records: false) }
      .to raise_error(StandardError, "geoserver down")
  end
end
