require "rails_helper"

describe Projekts::OverviewProjektUpdatedJob do
  let(:projekt) { create(:projekt) }
  let(:serialized) { { "name" => "Neuer Spielplatz", "phases" => [] } }
  let(:remote_projekts) { double("projekts", updated: nil) }
  let(:dt_client) { double("DtApi::Client", projekts: remote_projekts) }

  before do
    allow(Projekts::SerializeForOverview).to receive(:call).and_return(serialized)
    allow(DtApi::Client).to receive(:new).and_return(dt_client)
  end

  it "runs on the default queue" do
    expect(described_class.new(projekt).queue_name).to eq "default"
  end

  it "serializes the projekt and sends it to DT under the projekt id" do
    described_class.perform_now(projekt)

    expect(Projekts::SerializeForOverview).to have_received(:call).with(projekt)
    expect(remote_projekts).to have_received(:updated).with(projekt.id, serialized)
  end

  it "marks the projekt as present in the global overview" do
    projekt.update_column(:on_dt_global_overview, false)

    described_class.perform_now(projekt)

    expect(projekt.reload.on_dt_global_overview).to be true
  end

  it "marks the projekt without touching updated_at, so no further sync is triggered" do
    projekt.update_column(:on_dt_global_overview, false)
    updated_at = projekt.reload.updated_at

    described_class.perform_now(projekt)

    expect(projekt.reload.updated_at).to eq updated_at
  end

  it "lets a DT error reach the job runner and leaves the projekt unmarked" do
    projekt.update_column(:on_dt_global_overview, false)
    allow(remote_projekts).to receive(:updated).and_raise(StandardError, "DT unreachable")

    expect { described_class.perform_now(projekt) }.to raise_error(StandardError, "DT unreachable")

    expect(projekt.reload.on_dt_global_overview).to be false
  end

  it "lets a serialization error reach the job runner and sends nothing" do
    allow(Projekts::SerializeForOverview).to receive(:call).and_raise(StandardError, "broken phase")

    expect { described_class.perform_now(projekt) }.to raise_error(StandardError, "broken phase")

    expect(remote_projekts).not_to have_received(:updated)
  end
end
