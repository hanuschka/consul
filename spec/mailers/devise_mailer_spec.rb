require "rails_helper"

describe DeviseMailer do
  def html_of(email)
    (email.html_part || email).body.decoded.dup.force_encoding(Encoding::UTF_8)
  end

  let(:user) { create(:user, :unconfirmed, username: "Anna") }

  describe "#confirmation_instructions" do
    let(:email) { described_class.confirmation_instructions(user, "confirm-token-123") }

    it "goes to the user" do
      expect(email.to).to eq [user.email]
    end

    it "has the subject from the Devise translations" do
      expect(email.subject).to eq I18n.t("devise.mailer.confirmation_instructions.subject")
    end

    it "is sent from the address in the settings" do
      expect(email.from).to eq [Setting["mailer_from_address"]]
    end

    it "contains the confirmation link with the token" do
      expect(html_of(email)).to include("/users/confirmation?confirmation_token=confirm-token-123")
    end

    it "greets the user" do
      expect(html_of(email)).to include(user.recipient_greeting)
    end

    it "carries the bcc address from the secrets" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return("archiv@beispiel.de")

      expect(email.bcc).to eq ["archiv@beispiel.de"]
    end

    it "has no bcc address while the secret is blank" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return(nil)

      expect(email.bcc).to be_blank
    end

    context "when the user reads the platform in German" do
      let(:user) { create(:user, :unconfirmed, username: "Anna", locale: "de") }

      it "writes subject and text in German" do
        expect(email.subject).to eq I18n.t("devise.mailer.confirmation_instructions.subject", locale: :de)
        expect(html_of(email)).to include('lang="de"')
        expect(html_of(email)).to include(
          I18n.t("devise_views.mailer.confirmation_instructions.confirm_link", locale: :de)
        )
        expect(html_of(email)).to include("Hallo Anna,")
      end
    end
  end

  describe "#reset_password_instructions" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { described_class.reset_password_instructions(user, "reset-token-456") }

    it "goes to the user" do
      expect(email.to).to eq [user.email]
    end

    it "has the subject from the Devise translations" do
      expect(email.subject).to eq I18n.t("devise.mailer.reset_password_instructions.subject")
    end

    it "contains the password link with the token" do
      expect(html_of(email)).to include("/users/password/edit?reset_password_token=reset-token-456")
    end

    it "greets the user" do
      expect(html_of(email)).to include(user.recipient_greeting)
    end

    it "carries the bcc address from the secrets" do
      allow(Rails.application.secrets).to receive(:bcc_email).and_return("archiv@beispiel.de")

      expect(email.bcc).to eq ["archiv@beispiel.de"]
    end

    context "when the user reads the platform in German" do
      let(:user) { create(:user, username: "Anna", locale: "de") }

      it "writes subject and text in German" do
        expect(email.subject).to eq I18n.t("devise.mailer.reset_password_instructions.subject", locale: :de)
        expect(html_of(email)).to include('lang="de"')
        expect(html_of(email)).to include(
          I18n.t("devise_views.mailer.reset_password_instructions.change_link", locale: :de)
        )
      end
    end

    it "does not switch the language of the running process" do
      user.update!(locale: "de")

      email.body

      expect(I18n.locale).to eq :en
    end
  end
end
