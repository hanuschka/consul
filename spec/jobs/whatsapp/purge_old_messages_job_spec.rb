require "rails_helper"

describe Whatsapp::PurgeOldMessagesJob do
  let(:account) { create(:whatsapp_account) }
  let(:chat_memory) { { "ai_chat" => [{ "role" => "user" }], "ai_chain" => { "step" => 1 }, "last_idea_text" => "Bench" } }

  describe "messages" do
    it "deletes messages older than the default retention of 90 days" do
      old_message = create(:whatsapp_message, whatsapp_account: account, created_at: 91.days.ago)

      described_class.perform_now

      expect(Whatsapp::Message.exists?(old_message.id)).to be false
    end

    it "keeps messages inside the retention period" do
      recent_message = create(:whatsapp_message, whatsapp_account: account, created_at: 89.days.ago)

      described_class.perform_now

      expect(Whatsapp::Message.exists?(recent_message.id)).to be true
    end

    it "deletes old inbound and outbound messages alike" do
      create(:whatsapp_message, whatsapp_account: account, created_at: 100.days.ago)
      create(:whatsapp_message, :inbound, whatsapp_account: account, created_at: 100.days.ago)

      described_class.perform_now

      expect(Whatsapp::Message.count).to eq(0)
    end

    it "follows the configured retention period" do
      set_setting("whatsapp.message_retention_days", "30")
      old_message = create(:whatsapp_message, whatsapp_account: account, created_at: 31.days.ago)
      recent_message = create(:whatsapp_message, whatsapp_account: account, created_at: 29.days.ago)

      described_class.perform_now

      expect(Whatsapp::Message.where(id: [old_message.id, recent_message.id])).to contain_exactly(recent_message)
    end

    it "keeps the account itself" do
      create(:whatsapp_message, whatsapp_account: account, created_at: 100.days.ago)

      described_class.perform_now

      expect(Whatsapp::Account.exists?(account.id)).to be true
    end
  end

  describe "webhook events" do
    it "deletes raw events older than seven days" do
      old_event = create(:whatsapp_webhook_event, created_at: 8.days.ago)

      described_class.perform_now

      expect(Whatsapp::WebhookEvent.exists?(old_event.id)).to be false
    end

    it "keeps events from the last seven days" do
      recent_event = create(:whatsapp_webhook_event, created_at: 6.days.ago)

      described_class.perform_now

      expect(Whatsapp::WebhookEvent.exists?(recent_event.id)).to be true
    end

    it "is not stretched by the message retention setting" do
      set_setting("whatsapp.message_retention_days", "365")
      old_event = create(:whatsapp_webhook_event, created_at: 8.days.ago)

      described_class.perform_now

      expect(Whatsapp::WebhookEvent.exists?(old_event.id)).to be false
    end
  end

  describe "the assistant's chat memory" do
    it "strips ai_chat and ai_chain from a conversation idle past the retention period" do
      idle = create(:whatsapp_conversation, last_inbound_at: 91.days.ago, context: chat_memory)

      described_class.perform_now

      expect(idle.reload.context).to eq("last_idea_text" => "Bench")
    end

    it "keeps the memory of a conversation that wrote within the retention period" do
      active = create(:whatsapp_conversation, last_inbound_at: 5.days.ago, context: chat_memory)

      described_class.perform_now

      expect(active.reload.context).to eq(chat_memory)
    end

    it "judges a conversation without an inbound message by its last update" do
      stale = create(:whatsapp_conversation, last_inbound_at: nil, context: chat_memory)
      stale.update_columns(updated_at: 91.days.ago)
      fresh = create(:whatsapp_conversation, last_inbound_at: nil, context: chat_memory)

      described_class.perform_now

      expect(stale.reload.context).to eq("last_idea_text" => "Bench")
      expect(fresh.reload.context).to eq(chat_memory)
    end

    it "leaves an idle conversation without chat memory untouched" do
      idle = create(:whatsapp_conversation, last_inbound_at: 91.days.ago, context: { "last_idea_text" => "Bench" })

      described_class.perform_now

      expect(idle.reload.context).to eq("last_idea_text" => "Bench")
    end

    it "strips only one of the two keys when only one is present" do
      idle = create(:whatsapp_conversation, last_inbound_at: 91.days.ago, context: { "ai_chat" => [], "other" => 1 })

      described_class.perform_now

      expect(idle.reload.context).to eq("other" => 1)
    end

    it "keeps the conversation row itself" do
      idle = create(:whatsapp_conversation, last_inbound_at: 91.days.ago, context: chat_memory)

      described_class.perform_now

      expect(Whatsapp::Conversation.exists?(idle.id)).to be true
    end
  end
end
