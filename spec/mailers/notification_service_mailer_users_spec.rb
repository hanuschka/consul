require "rails_helper"

describe NotificationServiceMailer, "reverification mails" do
  let(:user) { create(:user, email: "buerger@example.org", last_name: "Mustermann") }

  def default_subject(action)
    I18n.t("custom.notification_service_mailers.#{action}.subject", locale: user.locale)
  end

  def customize(action, subject:, body:)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: nil,
      mailer_class: "NotificationServiceMailer",
      mailer_action: action.to_s,
      locale: user.locale,
      subject: subject,
      body: body
    )
  end

  describe "#user_reverification_failed" do
    let(:mail) { described_class.user_reverification_failed(user.id) }

    before { set_setting("url", "https://beteiligung.example.org") }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:user_reverification_failed)
    end

    it "greets the user and links to the account page of the platform" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "https://beteiligung.example.org/account"
    end

    it "uses the customized template with the platform url" do
      customize(:user_reverification_failed,
                subject: "Bitte neu verifizieren", body: "<p>Mehr unter {{ base_url }}/account</p>")

      expect(mail.subject).to eq "Bitte neu verifizieren"
      expect(mail.body.decoded).to include "https://beteiligung.example.org/account"
    end

    it "sends nothing to a user without an email address" do
      user.update_column(:email, nil)

      expect(mail.message).to be_a ActionMailer::Base::NullMail
    end
  end

  describe "#user_reverification_succeeded" do
    let(:mail) { described_class.user_reverification_succeeded(user.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:user_reverification_succeeded)
    end

    it "greets the user and confirms the verification" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include(
        I18n.t("custom.notification_service_mailers.user_reverification_succeeded.p1_html", locale: user.locale)
      )
    end

    it "uses the customized template" do
      customize(:user_reverification_succeeded,
                subject: "Verifiziert", body: "<p>{{ recipient_greeting }}, alles erledigt.</p>")

      expect(mail.subject).to eq "Verifiziert"
      expect(mail.body.decoded).to include "alles erledigt"
    end

    # pins today's behaviour: unlike user_reverification_failed, there is no guard for a missing email
    it "builds a mail without a recipient for a user without an email address" do
      user.update_column(:email, nil)

      expect(mail.to).to be_blank
    end
  end
end
