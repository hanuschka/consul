require "rails_helper"

describe Projekts::OverviewProjektDestroyedJob do
  let(:remote_projekts) { double("projekts", destroyed: nil) }
  let(:dt_client) { double("DtApi::Client", projekts: remote_projekts) }

  before { allow(DtApi::Client).to receive(:new).and_return(dt_client) }

  it "runs on the default queue" do
    expect(described_class.new(42).queue_name).to eq "default"
  end

  it "tells DT that the projekt with this id is gone" do
    described_class.perform_now(42)

    expect(remote_projekts).to have_received(:destroyed).with(42)
  end

  it "works with an id only, because the projekt may not exist locally any more" do
    expect(Projekt.with_hidden.exists?(424_242)).to be false

    expect { described_class.perform_now(424_242) }.not_to raise_error

    expect(remote_projekts).to have_received(:destroyed).with(424_242)
  end

  it "lets a DT error reach the job runner" do
    allow(remote_projekts).to receive(:destroyed).and_raise(StandardError, "DT unreachable")

    expect { described_class.perform_now(42) }.to raise_error(StandardError, "DT unreachable")
  end
end
