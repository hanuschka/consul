require "rails_helper"

describe Whatsapp::ProcessInboundMessageJob do
  include ActiveJob::TestHelper

  let(:account) { create(:whatsapp_account) }
  let!(:conversation) { account.conversation }
  let(:inbound_message) { create(:whatsapp_message, :inbound, whatsapp_account: account) }

  def advisory_locks_held
    ActiveRecord::Base.connection.select_value(
      "SELECT count(*) FROM pg_locks WHERE locktype = 'advisory' "       "AND database = (SELECT oid FROM pg_database WHERE datname = current_database()) "       "AND classid = #{described_class::LOCK_NAMESPACE}"
    ).to_i
  end

  before do
    allow(Whatsapp::Inbound::ProcessMessageService).to receive(:call)
    allow(Whatsapp::Send).to receive(:recovery_without_assistant)
    allow(Whatsapp::AiAssistant::TurnFailureReport).to receive(:exception)
    allow(Sentry).to receive(:capture_message)
  end

  it "does nothing for a message that does not exist" do
    described_class.perform_now(0)

    expect(Whatsapp::Inbound::ProcessMessageService).not_to have_received(:call)
  end

  describe "answering" do
    it "hands the message and its raw payload to the inbound service" do
      raw_message = { "type" => "text", "text" => { "body" => "Hallo" } }

      described_class.perform_now(inbound_message.id, raw_message)

      expect(Whatsapp::Inbound::ProcessMessageService)
        .to have_received(:call).with(whatsapp_message: inbound_message, raw_message: raw_message)
    end

    it "defaults to an empty raw payload" do
      described_class.perform_now(inbound_message.id)

      expect(Whatsapp::Inbound::ProcessMessageService)
        .to have_received(:call).with(whatsapp_message: inbound_message, raw_message: {})
    end

    it "answers in the locale of the conversation" do
      create(:whatsapp_message, whatsapp_account: account, language: "es")
      locale_seen = nil
      allow(Whatsapp::Inbound::ProcessMessageService).to receive(:call) { locale_seen = I18n.locale }

      described_class.perform_now(inbound_message.id)

      expect(locale_seen).to eq(:es)
    end

    it "sends no recovery message when the service succeeds" do
      described_class.perform_now(inbound_message.id)

      expect(Whatsapp::Send).not_to have_received(:recovery_without_assistant)
    end

    it "does not keep holding the conversation lock" do
      described_class.perform_now(inbound_message.id)

      expect(advisory_locks_held).to eq(0)
    end

    it "raises when the bot is switched on but this process has no credentials" do
      allow(Whatsapp).to receive(:switched_on?).and_return(true)
      allow(Whatsapp).to receive(:configured?).and_return(false)

      expect { described_class.new.perform(inbound_message.id) }
        .to raise_error(Whatsapp::MissingCredentialsError)
    end
  end

  describe "when answering fails" do
    let(:failure) { StandardError.new("boom") }

    before do
      allow(Whatsapp::Inbound::ProcessMessageService).to receive(:call).and_raise(failure)
    end

    it "does not raise, so nothing retries the same message" do
      expect { described_class.perform_now(inbound_message.id) }.not_to raise_error
    end

    it "reports the error with the conversation" do
      described_class.perform_now(inbound_message.id)

      expect(Whatsapp::AiAssistant::TurnFailureReport)
        .to have_received(:exception).with(failure, conversation: having_attributes(id: conversation.id))
    end

    it "tells the citizen with the retry and cancel recovery message" do
      described_class.perform_now(inbound_message.id)

      expect(Whatsapp::Send).to have_received(:recovery_without_assistant).with(
        conversation: having_attributes(id: conversation.id),
        body: a_kind_of(String),
        actions: %i[retry cancel]
      )
    end

    it "releases the conversation lock" do
      described_class.perform_now(inbound_message.id)

      expect(advisory_locks_held).to eq(0)
    end

    it "survives a recovery message that cannot be sent" do
      sending_failure = StandardError.new("send failed")
      allow(Whatsapp::Send).to receive(:recovery_without_assistant).and_raise(sending_failure)

      expect { described_class.perform_now(inbound_message.id) }.not_to raise_error
      expect(Whatsapp::AiAssistant::TurnFailureReport)
        .to have_received(:exception).with(sending_failure, conversation: having_attributes(id: conversation.id))
    end
  end

  describe "when another worker holds the conversation" do
    before do
      allow_any_instance_of(described_class).to receive(:acquire_lock).and_return(false)
    end

    it "does not process the message" do
      described_class.perform_now(inbound_message.id)

      expect(Whatsapp::Inbound::ProcessMessageService).not_to have_received(:call)
    end

    it "requeues itself in five seconds with the attempt counter raised" do
      freeze_time do
        raw_message = { "type" => "text" }

        described_class.perform_now(inbound_message.id, raw_message, 3)

        expect(described_class).to have_been_enqueued
          .with(inbound_message.id, raw_message, 4).at(5.seconds.from_now)
      end
    end

    it "counts the first requeue as attempt one" do
      described_class.perform_now(inbound_message.id)

      expect(described_class).to have_been_enqueued.with(inbound_message.id, {}, 1)
    end

    it "gives up after the last allowed attempt: no requeue, the citizen gets the recovery message" do
      described_class.perform_now(inbound_message.id, {}, described_class::MAX_CONTENDED_ATTEMPTS)

      expect(described_class).not_to have_been_enqueued
      expect(Whatsapp::Send).to have_received(:recovery_without_assistant).with(
        conversation: having_attributes(id: conversation.id),
        body: a_kind_of(String),
        actions: %i[retry cancel]
      )
    end

    it "reports a lock that never released to Sentry" do
      described_class.perform_now(inbound_message.id, {}, described_class::MAX_CONTENDED_ATTEMPTS)

      expect(Sentry).to have_received(:capture_message).with(
        "WhatsApp conversation lock never released",
        level: :error,
        fingerprint: ["whatsapp-conversation-lock"],
        extra: { whatsapp_conversation_id: conversation.id, waited_seconds: 120 }
      )
    end

    it "still requeues one attempt before the limit" do
      described_class.perform_now(inbound_message.id, {}, described_class::MAX_CONTENDED_ATTEMPTS - 1)

      expect(described_class).to have_been_enqueued
        .with(inbound_message.id, {}, described_class::MAX_CONTENDED_ATTEMPTS)
    end
  end
end
