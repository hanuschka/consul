require "rails_helper"

describe Whatsapp::BroadcastProjektBatchJob do
  let(:projekt) { create(:projekt) }
  let(:messages_api) { instance_double(WhatsappApi::Resources::Messages) }
  let!(:account) { create(:whatsapp_account) }
  let!(:other_account) { create(:whatsapp_account) }
  let(:account_ids) { [account.id, other_account.id] }

  def accepted
    double(:response, success?: true, message_id: "wamid.#{SecureRandom.hex(6)}", error_payload: {})
  end

  def run(ids = account_ids)
    described_class.perform_now(projekt.id, ids)
  end

  def broadcasts_to(an_account)
    Whatsapp::Message.where(
      whatsapp_account_id: an_account.id, projekt_id: projekt.id, kind: "template", direction: "outbound"
    )
  end

  before do
    allow(Whatsapp).to receive(:enabled?).and_return(true)
    allow(WhatsappApi::Client).to receive(:new).and_return(double(:client, messages: messages_api))
    allow(messages_api).to receive(:send_template) { accepted }
    allow(messages_api).to receive(:send_card_template) { accepted }

    set_setting("whatsapp.broadcast_template", "new_projekt_notice")
  end

  describe "with the text template only" do
    it "sends the template with the projekt title and link to every account of the batch" do
      run

      [account, other_account].each do |recipient|
        expect(messages_api).to have_received(:send_template).with(
          to: recipient.wa_id,
          name: "new_projekt_notice",
          language: "de",
          variables: [projekt.page.title, Whatsapp::ProjektLink.url(projekt)]
        )
      end
    end

    it "records an outbound template message per account, tied to the projekt" do
      run

      expect(broadcasts_to(account).pluck(:status)).to eq(["sent"])
      expect(broadcasts_to(other_account).pluck(:status)).to eq(["sent"])
    end

    it "sends in the configured template language" do
      set_setting("whatsapp.broadcast_template_language", "en")

      run

      expect(messages_api).to have_received(:send_template).with(hash_including(language: "en")).twice
    end

    it "records a failed message when the API refuses the send" do
      allow(messages_api).to receive(:send_template).and_return(
        double(:response, success?: false, message_id: nil, error_payload: { "code" => 131_026 })
      )

      run([account.id])

      expect(broadcasts_to(account).pluck(:status)).to eq(["failed"])
    end
  end

  describe "with an approved card template" do
    before do
      set_setting("whatsapp.broadcast_card_template", "projekt_card")
      allow(Whatsapp::ProjektCard).to receive(:subtitle).and_return("A short subtitle")
      allow(Whatsapp::ProjektCard).to receive(:image_url).and_return("https://example.org/header.jpg")
    end

    it "sends the card with the image, the subtitle and the projekt id as button variable" do
      run([account.id])

      expect(messages_api).to have_received(:send_card_template).with(
        to: account.wa_id,
        name: "projekt_card",
        language: "de",
        image_url: "https://example.org/header.jpg",
        variables: [projekt.page.title, "A short subtitle"],
        button_variable: projekt.id
      )
      expect(messages_api).not_to have_received(:send_template)
    end

    it "falls back to the text template without a subtitle" do
      allow(Whatsapp::ProjektCard).to receive(:subtitle).and_return(nil)

      run([account.id])

      expect(messages_api).to have_received(:send_template).once
      expect(messages_api).not_to have_received(:send_card_template)
    end

    it "falls back to the text template without a header image" do
      allow(Whatsapp::ProjektCard).to receive(:image_url).and_return(nil)

      run([account.id])

      expect(messages_api).to have_received(:send_template).once
      expect(messages_api).not_to have_received(:send_card_template)
    end
  end

  describe "who receives it" do
    it "skips accounts that already got this projekt's template" do
      create(:whatsapp_message, :template, whatsapp_account: account, projekt_id: projekt.id)

      run

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: other_account.wa_id))
    end

    it "retries an account whose earlier send to this projekt failed" do
      create(:whatsapp_message, :template, :failed, whatsapp_account: account, projekt_id: projekt.id)

      run([account.id])

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end

    it "still sends to an account that got another projekt's template" do
      create(:whatsapp_message, :template, whatsapp_account: account, projekt_id: create(:projekt).id)

      run([account.id])

      expect(messages_api).to have_received(:send_template).once
    end

    it "sends nothing on a second run of the same batch" do
      run
      run

      expect(messages_api).to have_received(:send_template).twice
    end

    it "leaves out ids that are not subscribed to new projekts" do
      opted_out = create(:whatsapp_account, :opted_out)
      muted = create(:whatsapp_account, notify_new_projekt: false)

      run([account.id, opted_out.id, muted.id])

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end

    it "ignores subscribers that are not part of the batch" do
      run([account.id])

      expect(messages_api).to have_received(:send_template).once.with(hash_including(to: account.wa_id))
    end
  end

  describe "guards" do
    it "does nothing for a projekt that does not exist" do
      described_class.perform_now(0, account_ids)

      expect(messages_api).not_to have_received(:send_template)
    end

    it "does nothing while the bot is not enabled" do
      allow(Whatsapp).to receive(:enabled?).and_return(false)

      run

      expect(messages_api).not_to have_received(:send_template)
    end

    it "does nothing without a broadcast template" do
      set_setting("whatsapp.broadcast_template", "")

      run

      expect(messages_api).not_to have_received(:send_template)
    end

    context "with a projekt that is no longer published" do
      let(:projekt) { create(:projekt, :deactivated) }

      it "does nothing" do
        run

        expect(messages_api).not_to have_received(:send_template)
        expect(Whatsapp::Message.count).to eq(0)
      end
    end

    it "raises when the bot is switched on but this process has no credentials" do
      allow(Whatsapp).to receive(:switched_on?).and_return(true)
      allow(Whatsapp).to receive(:configured?).and_return(false)

      expect { described_class.new.perform(projekt.id, account_ids) }
        .to raise_error(Whatsapp::MissingCredentialsError)
    end
  end
end
