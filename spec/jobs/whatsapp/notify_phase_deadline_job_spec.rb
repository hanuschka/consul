require "rails_helper"

describe Whatsapp::NotifyPhaseDeadlineJob do
  let(:messages_api) { instance_double(WhatsappApi::Resources::Messages) }
  let(:projekt) { create(:projekt) }
  let!(:account) { create(:whatsapp_account) }
  let(:approaching_date) { 3.days.from_now.to_date }
  let(:passed_date) { Date.yesterday }

  def accepted
    double(:response, success?: true, message_id: "wamid.#{SecureRandom.hex(6)}", error_payload: {})
  end

  def create_phase(end_date:, bot_submissions: true, selectable: true, factory: :proposal_phase, **attributes)
    create(factory, projekt: projekt, end_date: end_date, active: true, **attributes).tap do |phase|
      switch(phase, "feature.general.whatsapp_submissions", bot_submissions)
      switch(phase, "feature.resource.users_can_create_proposals", selectable)
    end
  end

  def switch(phase, key, on)
    phase.settings.find_or_create_by!(key: key).update!(value: on ? "active" : "")
  end

  before do
    allow(Whatsapp).to receive(:enabled?).and_return(true)
    allow(WhatsappApi::Client).to receive(:new).and_return(double(:client, messages: messages_api))
    allow(messages_api).to receive(:send_template) { accepted }
    allow(Whatsapp::NotificationFollowUp).to receive(:phase_deadline)

    set_setting("whatsapp.deadline_approaching_template", "deadline_soon")
    set_setting("whatsapp.deadline_passed_template", "deadline_over")
  end

  describe "a phase ending in three days" do
    let!(:projekt_phase) { create_phase(end_date: approaching_date) }

    it "sends the approaching template with the phase link" do
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(
        to: account.wa_id,
        name: "deadline_soon",
        language: "de",
        variables: [a_string_matching(/projekt_phase_id=#{projekt_phase.id}\b/)]
      )
    end

    it "records the message against the projekt" do
      described_class.perform_now

      expect(Whatsapp::Message.where(whatsapp_account_id: account.id, kind: "template").pluck(:projekt_id))
        .to eq([projekt.id])
    end

    it "claims the delivery for the account, phase and kind" do
      described_class.perform_now

      expect(Whatsapp::NotificationDelivery.where(
        whatsapp_account_id: account.id, projekt_phase_id: projekt_phase.id, kind: "deadline_approaching"
      )).to exist
    end

    it "offers the follow-up message after the template" do
      described_class.perform_now

      expect(Whatsapp::NotificationFollowUp).to have_received(:phase_deadline).once.with(
        account: account, projekt_phase: projekt_phase, kind: "deadline_approaching"
      )
    end

    it "uses the projekt link when the phase has no link of its own" do
      allow(Whatsapp::ProjektLink).to receive(:phase_url).and_return(nil)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template)
        .with(hash_including(variables: [Whatsapp::ProjektLink.url(projekt)]))
    end

    it "sends nothing a second time, also on a second run the same day" do
      described_class.perform_now
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once
      expect(Whatsapp::NotificationDelivery.count).to eq(1)
    end

    it "skips an account that was already told" do
      create(:whatsapp_notification_delivery,
        whatsapp_account: account, projekt_phase: projekt_phase, kind: "deadline_approaching")
      newcomer = create(:whatsapp_account)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: newcomer.wa_id))
    end

    it "does not send the passed template" do
      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template).with(hash_including(name: "deadline_over"))
    end

    it "reaches only accounts subscribed to approaching deadlines" do
      create(:whatsapp_account, notify_deadline_approaching: false)
      create(:whatsapp_account, :opted_out)
      create(:whatsapp_account, :unverified)
      create(:whatsapp_account, :unlinked)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end

    it "does nothing without an approaching template, and still handles the passed kind" do
      set_setting("whatsapp.deadline_approaching_template", "")
      create_phase(end_date: passed_date)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(hash_including(name: "deadline_over"))
    end
  end

  describe "a phase that ended yesterday" do
    let!(:projekt_phase) { create_phase(end_date: passed_date) }

    it "sends the passed template" do
      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(
        hash_including(to: account.wa_id, name: "deadline_over")
      )
    end

    it "claims the delivery under the passed kind" do
      described_class.perform_now

      expect(Whatsapp::NotificationDelivery.pluck(:kind)).to eq(["deadline_passed"])
    end

    it "follows up with the passed kind" do
      described_class.perform_now

      expect(Whatsapp::NotificationFollowUp).to have_received(:phase_deadline).once.with(
        account: account, projekt_phase: projekt_phase, kind: "deadline_passed"
      )
    end

    it "reaches only accounts subscribed to passed deadlines" do
      create(:whatsapp_account, notify_deadline_passed: false)

      described_class.perform_now

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end

    it "does nothing without a passed template" do
      set_setting("whatsapp.deadline_passed_template", "")

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
    end
  end

  describe "phases it leaves alone" do
    it "ignores a phase ending on another day" do
      create_phase(end_date: 2.days.from_now.to_date)
      create_phase(end_date: 4.days.from_now.to_date)

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
    end

    it "ignores a phase type the bot has no submission flow for" do
      create_phase(end_date: approaching_date, factory: :voting_phase)

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
    end

    it "ignores a phase whose bot submissions are switched off" do
      create_phase(end_date: approaching_date, bot_submissions: false)

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
    end

    it "ignores a phase citizens cannot submit to" do
      create_phase(end_date: approaching_date, selectable: false)

      described_class.perform_now

      expect(messages_api).not_to have_received(:send_template)
    end

    context "with a projekt that is not published" do
      let(:projekt) { create(:projekt, :deactivated) }

      it "sends nothing" do
        create_phase(end_date: approaching_date)

        described_class.perform_now

        expect(messages_api).not_to have_received(:send_template)
      end
    end
  end

  describe "guards" do
    before { create_phase(end_date: approaching_date) }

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
