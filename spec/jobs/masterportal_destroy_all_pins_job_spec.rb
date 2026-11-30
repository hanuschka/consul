require "rails_helper"

describe MasterportalDestroyAllPinsJob do
  let(:projekt_phase) { create(:proposal_phase) }

  before { allow(Masterportal::DestroyAllPinsService).to receive(:call) }

  it "runs on the default queue" do
    expect(described_class.new.queue_name).to eq "default"
  end

  it "destroys the pins of the phase through the service" do
    described_class.perform_now(projekt_phase_id: projekt_phase.id)

    expect(Masterportal::DestroyAllPinsService).to have_received(:call).with(projekt_phase: projekt_phase)
  end

  it "fails for an unknown phase, unlike the taxonomy sync", :aggregate_failures do
    expect { described_class.perform_now(projekt_phase_id: 0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(Masterportal::DestroyAllPinsService).not_to have_received(:call)
  end

  it "lets an error from the service reach the job runner" do
    allow(Masterportal::DestroyAllPinsService).to receive(:call).and_raise(StandardError, "destroy failed")

    expect { described_class.perform_now(projekt_phase_id: projekt_phase.id) }
      .to raise_error(StandardError, "destroy failed")
  end
end
