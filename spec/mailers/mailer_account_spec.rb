require "rails_helper"

describe Mailer do
  def html_of(email)
    (email.html_part || email).body.decoded.dup.force_encoding(Encoding::UTF_8)
  end

  def customize(action, subject: nil, body: nil, locale: I18n.default_locale)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: nil, mailer_class: "Mailer", mailer_action: action,
      locale: locale, subject: subject, body: body
    )
  end

  describe "#email_verification" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { Mailer.email_verification(user, "amt@beispiel.de", "tok123", "1", "12345678Z") }

    it "goes to the address that is being verified, not to the account address" do
      expect(email.to).to eq ["amt@beispiel.de"]
    end

    it "has the default subject" do
      expect(email.subject).to eq I18n.t("mailers.email_verification.subject")
    end

    it "greets the user and contains the verification link and the document number" do
      body = html_of(email)

      expect(body).to include(user.recipient_greeting)
      expect(body).to include("/email?email_verification_token=tok123")
      expect(body).to include("12345678Z")
    end

    it "is not delivered to an @example.com address" do
      mail = Mailer.email_verification(user, "amt@example.com", "tok123", "1", "12345678Z")

      expect { mail.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#already_confirmed" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { Mailer.already_confirmed(user) }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.already_confirmed.subject")
    end

    it "links to the password reset" do
      expect(html_of(email)).to include("/users/password/new")
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("already_confirmed", subject: "Bereits bestaetigt, {{ username }}",
                                     body: "<p>{{ recipient_greeting }} {{ new_password_url }}</p>")

      expect(email.subject).to eq "Bereits bestaetigt, Anna"
      expect(html_of(email)).to include(user.recipient_greeting)
      expect(html_of(email)).to include("/users/password/new")
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#manual_verification_confirmation" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { Mailer.manual_verification_confirmation(user) }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.manual_verification_confirmation.subject")
    end

    it "greets the user and shows the default text" do
      expect(html_of(email)).to include(user.recipient_greeting)
      expect(html_of(email)).to include(I18n.t("mailers.manual_verification_confirmation.p2"))
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#newsletter_subscription_for_existing_user" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { Mailer.newsletter_subscription_for_existing_user(user) }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.newsletter_subscription_for_existing_user.subject")
    end

    it "links to the account settings" do
      expect(html_of(email)).to include("/account")
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#existing_stamp_notify_existing_user" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { Mailer.existing_stamp_notify_existing_user(user) }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.existing_stamp_notify_existing_user.subject")
    end

    it "greets the user and explains the verification attempt" do
      expect(html_of(email)).to include(user.recipient_greeting)
      expect(html_of(email)).to include(I18n.t("mailers.existing_stamp_notify_existing_user.p1"))
    end

    it "uses the administrators' subject and body" do
      customize("existing_stamp_notify_existing_user", subject: "Hinweis fuer {{ username }}",
                                                       body: "<p>{{ recipient_greeting }}</p>")

      expect(email.subject).to eq "Hinweis fuer Anna"
      expect(html_of(email)).to include(user.recipient_greeting)
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#existing_stamp_notify_new_user" do
    let(:email) { Mailer.existing_stamp_notify_new_user("neu@beispiel.de") }

    it "goes to the given address with the default subject" do
      expect(email.to).to eq ["neu@beispiel.de"]
      expect(email.subject).to eq I18n.t("mailers.existing_stamp_notify_new_user.subject")
    end

    it "asks to log in with the address used first" do
      expect(html_of(email)).to include(I18n.t("mailers.existing_stamp_notify_new_user.p1"))
    end

    it "uses the administrators' subject and body" do
      customize("existing_stamp_notify_new_user", subject: "Adresse bereits genutzt",
                                                  body: "<p>Bitte alte Adresse nutzen</p>")

      expect(email.subject).to eq "Adresse bereits genutzt"
      expect(html_of(email)).to include("Bitte alte Adresse nutzen")
    end

    it "is not delivered to an @example.com address" do
      mail = Mailer.existing_stamp_notify_new_user("neu@example.com")

      expect { mail.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#user_verification_failed" do
    let(:user) { create(:user, username: "Anna") }
    let(:email) { Mailer.user_verification_failed(user) }

    it "goes to the user with the default subject" do
      expect(email.to).to eq [user.email]
      expect(email.subject).to eq I18n.t("mailers.user_verification_failed.subject")
    end

    it "lists the reasons and links to the residence verification" do
      body = html_of(email)

      expect(body).to include(I18n.t("mailers.user_verification_failed.b1_title"))
      expect(body).to include("/residence/new")
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("user_verification_failed", subject: "Nochmal versuchen",
                                            body: "<p>{{ recipient_greeting }} {{ verification_url }}</p>")

      expect(email.subject).to eq "Nochmal versuchen"
      expect(html_of(email)).to include("/residence/new")
    end

    it "is not delivered to an @example.com address" do
      user.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#user_invite" do
    let(:email) { Mailer.user_invite("neu@beispiel.de") }

    it "goes to the given address" do
      expect(email.to).to eq ["neu@beispiel.de"]
    end

    it "has the default subject with the name of the organization" do
      expect(email.subject).to eq I18n.t("mailers.user_invite.subject", org_name: Setting["org_name"])
    end

    it "links to the registration" do
      expect(html_of(email)).to include("/users/sign_up")
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("user_invite", subject: "Einladung zu {{ org_name }}",
                               body: "<p>Hier: {{ registration_url }}</p>")

      expect(email.subject).to eq "Einladung zu #{Setting["org_name"]}"
      expect(html_of(email)).to include("/users/sign_up")
    end

    it "always uses the template of the default language, whatever language is active" do
      customize("user_invite", subject: "Default language")
      customize("user_invite", subject: "Deutsche Fassung", locale: "de")

      subject = I18n.with_locale(:de) { Mailer.user_invite("neu@beispiel.de").subject }

      expect(subject).to eq "Default language"
    end

    it "falls back to the default text while the template is empty" do
      customize("user_invite", subject: "", body: "")

      expect(email.subject).to eq I18n.t("mailers.user_invite.subject", org_name: Setting["org_name"])
    end

    it "is not delivered to an @example.com address" do
      expect { Mailer.user_invite("neu@example.com").deliver_now }
        .not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is not delivered without an address" do
      expect { Mailer.user_invite("").deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#pending_role_invite" do
    let(:assignment) { PendingRoleAssignment.create!(email: "neu@beispiel.de", role_type: "Moderator") }
    let(:role_name) { I18n.t("mailers.pending_role_invite.roles.moderator", default: "Moderator") }
    let(:email) { Mailer.pending_role_invite(assignment) }

    it "goes to the invited address" do
      expect(email.to).to eq ["neu@beispiel.de"]
    end

    it "has a subject that names the role" do
      expect(email.subject).to eq I18n.t("mailers.pending_role_invite.subject", role_name: role_name)
    end

    it "links to the registration with the invitation token in the html and the text part" do
      link = "/users/sign_up?invitation_token=#{assignment.invitation_token}"

      expect(email.html_part.body.decoded).to include(link)
      expect(email.text_part.body.decoded).to include(link)
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("pending_role_invite", subject: "Rolle: {{ role_name }}",
                                       body: "<p>{{ org_name }} {{ registration_url }}</p>")

      expect(email.subject).to eq "Rolle: #{role_name}"
      expect(html_of(email)).to include("invitation_token=#{assignment.invitation_token}")
    end

    it "is not delivered to an @example.com address" do
      assignment.update_columns(email: "neu@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end
