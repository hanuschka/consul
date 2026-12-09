require "rails_helper"

describe Whatsapp::IngestWebhookJob do
  it "hands the webhook event id to the ingest service" do
    allow(Whatsapp::Inbound::IngestWebhookService).to receive(:call)

    described_class.perform_now(42)

    expect(Whatsapp::Inbound::IngestWebhookService).to have_received(:call).with(event_id: 42)
  end

  it "runs with the reply priority" do
    expect(described_class.new.priority).to eq(Whatsapp::REPLY_PRIORITY)
  end

  it "ignores an event id that no longer exists" do
    expect { described_class.perform_now(0) }.not_to raise_error
  end

  it "marks a stored empty event as processed" do
    event = create(:whatsapp_webhook_event, payload: {})

    described_class.perform_now(event.id)

    expect(event.reload.processed_at).to be_present
  end
end
