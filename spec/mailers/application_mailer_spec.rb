require "rails_helper"

describe ApplicationMailer do
  before do
    stub_const("ApplicationMailerProbe", Class.new(ApplicationMailer) do
      def hello(recipient)
        mail(to: recipient, subject: "Probe", body: "Hello")
      end
    end)
  end

  let(:email) { ApplicationMailerProbe.hello("anna@beispiel.de") }

  describe "the sender" do
    it "is taken from the settings mailer_from_name and mailer_from_address" do
      set_setting("mailer_from_name", "Stadt Beispiel")
      set_setting("mailer_from_address", "beteiligung@stadt.example")

      expect(email.from).to eq ["beteiligung@stadt.example"]
      expect(email[:from].display_names).to eq ["Stadt Beispiel"]
    end

    it "follows a change of the settings from one mail to the next" do
      set_setting("mailer_from_address", "erste@stadt.example")
      expect(ApplicationMailerProbe.hello("anna@beispiel.de").from).to eq ["erste@stadt.example"]

      set_setting("mailer_from_address", "zweite@stadt.example")
      expect(ApplicationMailerProbe.hello("anna@beispiel.de").from).to eq ["zweite@stadt.example"]
    end
  end

  describe "the bcc address" do
    it "is added when the secret bcc_email is set" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return("archiv@beispiel.de")

      expect(email.bcc).to eq ["archiv@beispiel.de"]
    end

    it "is left out when the secret bcc_email is blank" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return("")

      expect(email.bcc).to be_blank
    end

    it "is left out when the secret bcc_email is missing" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return(nil)

      expect(email.bcc).to be_blank
    end

    it "does not replace the recipient" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return("archiv@beispiel.de")

      expect(email.to).to eq ["anna@beispiel.de"]
    end
  end

  describe "the bcc address of Mailer" do
    it "is added to every mail that inherits from it" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return("archiv@beispiel.de")

      expect(Mailer.user_invite("neu@beispiel.de").bcc).to eq ["archiv@beispiel.de"]
    end
  end
end
