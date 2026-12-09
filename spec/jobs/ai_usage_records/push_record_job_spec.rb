require "rails_helper"

describe AiUsageRecords::PushRecordJob do
  let(:usage_records) { double("consul_ai_usage_records", create_batch: nil) }
  let(:dt_client) { double("DtApi::Client", consul_ai_usage_records: usage_records) }
  let(:snapshot) { { "feature" => "projekt_banner", "tokens" => 120 } }

  before do
    allow(Dt).to receive(:connected?).and_return(true)
    allow(DtApi::Client).to receive(:new).and_return(dt_client)
  end

  it "pushes the snapshot to DT as a batch of one" do
    described_class.perform_now(snapshot)

    expect(usage_records).to have_received(:create_batch).with([snapshot])
  end

  it "does nothing for a blank snapshot" do
    described_class.perform_now(nil)
    described_class.perform_now({})

    expect(DtApi::Client).not_to have_received(:new)
  end

  it "does nothing while the instance is not connected to DT" do
    allow(Dt).to receive(:connected?).and_return(false)

    described_class.perform_now(snapshot)

    expect(DtApi::Client).not_to have_received(:new)
  end

  it "logs a failing push instead of raising, so the job is not retried" do
    allow(usage_records).to receive(:create_batch).and_raise(StandardError, "DT unreachable")
    allow(Rails.logger).to receive(:error)

    expect { described_class.perform_now(snapshot) }.not_to raise_error

    expect(Rails.logger).to have_received(:error).with("[AiUsageRecord] Failed to push record to DT: DT unreachable")
  end

  it "swallows a failure while building the client as well" do
    allow(DtApi::Client).to receive(:new).and_raise(StandardError, "no credentials")
    allow(Rails.logger).to receive(:error)

    expect { described_class.perform_now(snapshot) }.not_to raise_error

    expect(Rails.logger).to have_received(:error).with(/no credentials/)
  end
end
