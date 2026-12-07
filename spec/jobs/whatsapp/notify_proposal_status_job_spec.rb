require "rails_helper"

describe Whatsapp::NotifyProposalStatusJob do
  let(:messages_api) { instance_double(WhatsappApi::Resources::Messages) }
  let(:author) { create(:user) }
  let!(:account) { create(:whatsapp_account, user: author) }
  let(:proposal) { create(:proposal, author: author) }
  let(:proposal_url) { "https://example.org/proposals/#{proposal.id}" }

  def accepted
    double(:response, success?: true, message_id: "wamid.#{SecureRandom.hex(6)}", error_payload: {})
  end

  before do
    allow(Whatsapp).to receive(:enabled?).and_return(true)
    allow(WhatsappApi::Client).to receive(:new).and_return(double(:client, messages: messages_api))
    allow(messages_api).to receive(:send_template) { accepted }
    allow(Whatsapp::PublishedResourceUrl).to receive(:call) { proposal_url }
    allow(Whatsapp::NotificationFollowUp).to receive(:proposal_status)

    set_setting("whatsapp.status_change_template", "proposal_status")
  end

  it "accepts the three event types of a citizen's own proposal" do
    expect(described_class::NOTIFICATION_TYPES).to eq(%i[new_supports new_comments moderation_decision])
  end

  describe "the author's push" do
    it "sends the status template with only the proposal link" do
      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).to have_received(:send_template).once.with(
        to: account.wa_id, name: "proposal_status", language: "de", variables: [proposal_url]
      )
    end

    it "records the message against the projekt of the proposal's phase" do
      described_class.perform_now(proposal.id, :new_supports)

      expect(Whatsapp::Message.where(whatsapp_account_id: account.id, kind: "template").pluck(:projekt_id))
        .to eq([proposal.projekt_phase.projekt_id])
    end

    it "offers the follow-up message" do
      described_class.perform_now(proposal.id, :new_supports)

      expect(Whatsapp::NotificationFollowUp)
        .to have_received(:proposal_status).once.with(account: account, proposal: proposal)
    end

    it "takes the type as a string too" do
      described_class.perform_now(proposal.id, "new_comments")

      expect(messages_api).to have_received(:send_template).once
    end

    # pins today's behaviour: unlike the deadline jobs there is no delivery receipt, so every call sends again
    it "sends again on every call" do
      described_class.perform_now(proposal.id, :new_supports)
      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).to have_received(:send_template).twice
    end
  end

  describe "the notification type the author switched on" do
    %i[new_supports new_comments moderation_decision].each do |type|
      it "sends for #{type} when the author subscribed to it" do
        described_class.perform_now(proposal.id, type)

        expect(messages_api).to have_received(:send_template).once
      end

      it "stays silent for #{type} when the author switched it off" do
        account.disable_notification!(type)

        described_class.perform_now(proposal.id, type)

        expect(messages_api).not_to have_received(:send_template)
      end
    end

    it "does not let one switched-off type silence the others" do
      account.disable_notification!(:new_comments)

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).to have_received(:send_template).once
    end

    it "ignores a type that is not one of the three" do
      described_class.perform_now(proposal.id, :new_projekt)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "ignores an unknown type" do
      described_class.perform_now(proposal.id, "something_else")

      expect(messages_api).not_to have_received(:send_template)
    end
  end

  describe "who is notified" do
    it "never writes to another subscriber" do
      create(:whatsapp_account)

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end

    it "stays silent when the author has no linked account" do
      account.destroy!

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "stays silent when the author opted out of the channel" do
      account.opt_out!

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "stays silent when the account is not verified" do
      account.update!(verified_at: nil)

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "stays silent when the account never opted in" do
      account.update!(opt_in_at: nil)

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "stays silent for a proposal without an author" do
      proposal.update_columns(author_id: nil)

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end
  end

  describe "guards" do
    it "does nothing for a proposal that does not exist" do
      described_class.perform_now(0, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "does nothing without a status template" do
      set_setting("whatsapp.status_change_template", "")

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "sends nothing for a proposal the public cannot open" do
      allow(Whatsapp::PublishedResourceUrl).to receive(:call).and_return(nil)

      described_class.perform_now(proposal.id, :moderation_decision)

      expect(messages_api).not_to have_received(:send_template)
      expect(Whatsapp::NotificationFollowUp).not_to have_received(:proposal_status)
    end

    it "does nothing while the bot is not enabled" do
      allow(Whatsapp).to receive(:enabled?).and_return(false)

      described_class.perform_now(proposal.id, :new_supports)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "raises when the bot is switched on but this process has no credentials" do
      allow(Whatsapp).to receive(:switched_on?).and_return(true)
      allow(Whatsapp).to receive(:configured?).and_return(false)

      expect { described_class.new.perform(proposal.id, :new_supports) }
        .to raise_error(Whatsapp::MissingCredentialsError)
    end
  end
end
