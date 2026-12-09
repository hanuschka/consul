require "rails_helper"

describe Whatsapp::ConfirmLinkReplyJob do
  let(:account) { create(:whatsapp_account) }

  before do
    allow(Whatsapp).to receive(:enabled?).and_return(true)
    allow(Whatsapp::Accounts::LinkOutcomeService).to receive(:confirmed)
    allow(Whatsapp::Accounts::LinkOutcomeService).to receive(:error)
  end

  it "sends the confirmation by default" do
    described_class.perform_now(account.id)

    expect(Whatsapp::Accounts::LinkOutcomeService)
      .to have_received(:confirmed).with(conversation: account.conversation)
    expect(Whatsapp::Accounts::LinkOutcomeService).not_to have_received(:error)
  end

  it "sends the confirmation for the outcome linked" do
    described_class.perform_now(account.id, "linked")

    expect(Whatsapp::Accounts::LinkOutcomeService).to have_received(:confirmed).once
  end

  it "reports any other outcome as the error reason" do
    described_class.perform_now(account.id, "expired")

    expect(Whatsapp::Accounts::LinkOutcomeService)
      .to have_received(:error).with(conversation: account.conversation, reason: "expired")
    expect(Whatsapp::Accounts::LinkOutcomeService).not_to have_received(:confirmed)
  end

  it "accepts the outcome as a symbol" do
    described_class.perform_now(account.id, :linked)

    expect(Whatsapp::Accounts::LinkOutcomeService).to have_received(:confirmed).once
  end

  it "replies in the locale of the conversation" do
    create(:whatsapp_message, whatsapp_account: account, language: "es")
    locale_seen = nil
    allow(Whatsapp::Accounts::LinkOutcomeService).to receive(:confirmed) { locale_seen = I18n.locale }

    described_class.perform_now(account.id)

    expect(locale_seen).to eq(:es)
  end

  it "does nothing for an account that does not exist" do
    described_class.perform_now(0)

    expect(Whatsapp::Accounts::LinkOutcomeService).not_to have_received(:confirmed)
  end

  it "does nothing while the bot is not enabled" do
    allow(Whatsapp).to receive(:enabled?).and_return(false)

    described_class.perform_now(account.id)

    expect(Whatsapp::Accounts::LinkOutcomeService).not_to have_received(:confirmed)
  end

  it "raises when the bot is switched on but this process has no credentials" do
    allow(Whatsapp).to receive(:switched_on?).and_return(true)
    allow(Whatsapp).to receive(:configured?).and_return(false)

    expect { described_class.new.perform(account.id) }
      .to raise_error(Whatsapp::MissingCredentialsError)
  end
end
