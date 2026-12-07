require "rails_helper"

describe Whatsapp::NotifyVotingPhaseJob do
  let(:messages_api) { instance_double(WhatsappApi::Resources::Messages) }
  let(:projekt) { create(:projekt) }
  let!(:account) { create(:whatsapp_account) }
  let(:votable) { false }
  let(:poll) { projekt_phase.poll }
  let(:start_date) { Date.current }
  let(:end_date) { nil }
  let(:phase_active) { true }
  let(:publish_poll) { true }

  let!(:projekt_phase) do
    create(:voting_phase, projekt: projekt, start_date: start_date, end_date: end_date, active: phase_active)
      .tap { |phase| phase.poll.update_columns(published: true) if publish_poll }
  end

  def accepted
    double(:response, success?: true, message_id: "wamid.#{SecureRandom.hex(6)}", error_payload: {})
  end

  before do
    allow(Whatsapp).to receive(:enabled?).and_return(true)
    allow(WhatsappApi::Client).to receive(:new).and_return(double(:client, messages: messages_api))
    allow(messages_api).to receive(:send_template) { accepted }
    allow(messages_api).to receive(:send_reply_button_template) { accepted }
    allow(messages_api).to receive(:send_link_button_template) { accepted }
    allow(Whatsapp::VotableBallotQuery).to receive(:for) { votable ? poll : nil }

    set_setting("whatsapp.voting_started_template", "vote_open")
    set_setting("whatsapp.voting_ending_template", "vote_closing")
  end

  describe "a vote that opens today" do
    it "sends the plain template with the ballot link" do
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(
        to: account.wa_id,
        name: "vote_open",
        language: "de",
        variables: [Whatsapp::ProjektLink.poll_ballot_url(poll)]
      )
    end

    it "records the message against the projekt" do
      described_class.perform_now

      expect(Whatsapp::Message.where(whatsapp_account_id: account.id, kind: "template").pluck(:projekt_id))
        .to eq([projekt.id])
    end

    it "claims the delivery under the voting_started kind" do
      described_class.perform_now

      expect(Whatsapp::NotificationDelivery.where(
        whatsapp_account_id: account.id, projekt_phase_id: projekt_phase.id, kind: "voting_started"
      )).to exist
    end

    context "when the chat can carry the ballot and the action template is set" do
      let(:votable) { true }

      before do
        set_setting("whatsapp.voting_started_action_template", "vote_open_action")
        set_setting("whatsapp.voting_started_link_template", "vote_open_link")
      end

      it "sends the reply-button template whose payload opens the phase" do
        described_class.perform_now

        expect(messages_api).to have_received(:send_reply_button_template).once.with(
          to: account.wa_id,
          name: "vote_open_action",
          language: "de",
          payload: Whatsapp::FlowActions.id_for(action: :phase_open, param: projekt_phase.id)
        )
        expect(messages_api).not_to have_received(:send_link_button_template)
        expect(messages_api).not_to have_received(:send_template)
      end
    end

    context "when the chat can carry the ballot but only the link template is set" do
      let(:votable) { true }

      before { set_setting("whatsapp.voting_started_link_template", "vote_open_link") }

      it "sends the link-button template with the poll id" do
        described_class.perform_now

        expect(messages_api).to have_received(:send_link_button_template).once.with(
          to: account.wa_id, name: "vote_open_link", language: "de", button_variable: poll.id
        )
      end
    end

    context "when the chat cannot carry the ballot" do
      let(:votable) { false }

      before do
        set_setting("whatsapp.voting_started_action_template", "vote_open_action")
        set_setting("whatsapp.voting_started_link_template", "vote_open_link")
      end

      it "skips the action template and sends the link-button one" do
        described_class.perform_now

        expect(messages_api).to have_received(:send_link_button_template).once.with(
          hash_including(name: "vote_open_link", button_variable: poll.id)
        )
        expect(messages_api).not_to have_received(:send_reply_button_template)
      end

      it "falls back to the plain template when no link template is set" do
        set_setting("whatsapp.voting_started_link_template", "")

        described_class.perform_now

        expect(messages_api).to have_received(:send_template).once.with(hash_including(name: "vote_open"))
      end
    end

    it "sends nothing and claims nothing when no template for the kind is set" do
      set_setting("whatsapp.voting_started_template", "")

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
      expect(Whatsapp::NotificationDelivery.count).to eq(0)
    end

    it "sends nothing a second time" do
      described_class.perform_now
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once
      expect(Whatsapp::NotificationDelivery.count).to eq(1)
    end

    it "does not push again under a different template variant once the account was told" do
      described_class.perform_now
      allow(Whatsapp::VotableBallotQuery).to receive(:for).and_return(poll)
      set_setting("whatsapp.voting_started_action_template", "vote_open_action")

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_reply_button_template)
    end

    it "skips an account that was already told" do
      create(:whatsapp_notification_delivery,
        whatsapp_account: account, projekt_phase: projekt_phase, kind: "voting_started")
      newcomer = create(:whatsapp_account)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: newcomer.wa_id))
    end

    it "does not send the ending template" do
      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template).with(hash_including(name: "vote_closing"))
    end
  end

  describe "a vote that closes in three days" do
    let(:start_date) { 10.days.ago.to_date }
    let(:end_date) { 3.days.from_now.to_date }

    it "sends the ending template under the voting_ending kind" do
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(
        to: account.wa_id,
        name: "vote_closing",
        language: "de",
        variables: [Whatsapp::ProjektLink.poll_ballot_url(poll)]
      )
      expect(Whatsapp::NotificationDelivery.pluck(:kind)).to eq(["voting_ending"])
    end

    it "uses the ending button variants" do
      allow(Whatsapp::VotableBallotQuery).to receive(:for).and_return(poll)
      set_setting("whatsapp.voting_ending_action_template", "vote_closing_action")

      described_class.perform_now

      expect(messages_api).to have_received(:send_reply_button_template)
        .once.with(hash_including(name: "vote_closing_action"))
    end

    it "does nothing without an ending template" do
      set_setting("whatsapp.voting_ending_template", "")

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
    end
  end

  describe "a vote that opens today and closes in three days" do
    let(:end_date) { 3.days.from_now.to_date }

    it "pushes both kinds" do
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).twice
      expect(Whatsapp::NotificationDelivery.pluck(:kind)).to contain_exactly("voting_started", "voting_ending")
    end
  end

  describe "who receives it" do
    it "uses the deadline subscription for both pushes" do
      create(:whatsapp_account, notify_deadline_approaching: false)
      create(:whatsapp_account, notify_new_projekt: false)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).twice
    end

    it "leaves out opted-out, unverified and unlinked accounts" do
      create(:whatsapp_account, :opted_out)
      create(:whatsapp_account, :unverified)
      create(:whatsapp_account, :unlinked)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end
  end

  describe "votes it leaves alone" do
    context "with no start date" do
      let(:start_date) { nil }

      it "never announces the opening" do
        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
      end
    end

    context "when the vote opens on another day" do
      let(:start_date) { 1.day.from_now.to_date }

      it "sends nothing" do
        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
      end
    end

    context "when the vote closes on another day" do
      let(:start_date) { 10.days.ago.to_date }
      let(:end_date) { 2.days.from_now.to_date }

      it "sends nothing" do
        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
      end
    end

    context "when the phase is not active" do
      let(:phase_active) { false }

      it "sends nothing" do
        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
      end
    end

    context "when the phase has no published ballot" do
      let(:publish_poll) { false }

      it "sends nothing and claims nothing" do
        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
        expect(Whatsapp::NotificationDelivery.count).to eq(0)
      end
    end

    context "when the projekt is not published" do
      let(:projekt) { create(:projekt, :deactivated) }

      it "sends nothing" do
        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
      end
    end
  end

  describe "guards" do
    it "does nothing while the bot is not enabled" do
      allow(Whatsapp).to receive(:enabled?).and_return(false)

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
      expect(Whatsapp::NotificationDelivery.count).to eq(0)
    end

    it "raises when the bot is switched on but this process has no credentials" do
      allow(Whatsapp).to receive(:switched_on?).and_return(true)
      allow(Whatsapp).to receive(:configured?).and_return(false)

      expect { described_class.new.perform }.to raise_error(Whatsapp::MissingCredentialsError)
    end
  end
end
