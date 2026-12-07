require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails that confirm an account or an address", type: :request do
  include ActiveJob::TestHelper

  let(:password) { "Aa12345678!" }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("extra_fields.registration.extended", nil)
    set_setting("extra_fields.registration.check_documents", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def confirmation_mail(user, opts = {})
    have_enqueued_mail(DeviseMailer, :confirmation_instructions).with(user, anything, opts)
  end

  describe "signing up" do
    let(:email) { "lena.vogt@example.org" }

    def sign_up(extra_params = {})
      post user_registration_path, params: {
        user: { username: "Lena Vogt", email: email, password: password, password_confirmation: password,
                terms_data_storage: "1", terms_data_protection: "1", terms_general: "1" }
      }.merge(extra_params)
    end

    it "sends the confirmation link to the new account, in the background" do
      expect { sign_up }.to have_enqueued_mail(DeviseMailer, :confirmation_instructions).once

      expect(User.find_by!(email: email)).not_to be_confirmed
    end

    it "sends nothing when the address comes with the link of a role invitation" do
      invitation = PendingRoleAssignment.create!(email: email, role_type: "Moderator")

      expect { sign_up(invitation_token: invitation.invitation_token) }
        .not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(User.find_by!(email: email)).to be_confirmed
    end

    it "sends nothing when the form is not valid" do
      expect { sign_up(user: { email: email, username: "Lena Vogt" }) }
        .not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(User.find_by(email: email)).to be_nil
    end
  end

  describe "asking for the confirmation link again" do
    def resend_to(address)
      post user_confirmation_path, params: { user: { email: address }}
    end

    it "sends a new link to an account that is not confirmed yet" do
      user = create(:user, :unconfirmed, email: "offen@example.org")

      expect { resend_to("offen@example.org") }.to confirmation_mail(user)

      expect(response).to redirect_to(new_user_session_path)
    end

    it "does not tell an unconfirmed account that it is already confirmed" do
      create(:user, :unconfirmed, email: "offen@example.org")

      expect { resend_to("offen@example.org") }.not_to have_enqueued_mail(Mailer, :already_confirmed)

      expect(response).to redirect_to(new_user_session_path)
    end

    it "tells a confirmed account that it is already confirmed instead of sending a link" do
      user = create(:user, email: "fertig@example.org")

      expect { resend_to("fertig@example.org") }
        .to have_enqueued_mail(Mailer, :already_confirmed).with(user)
        .and not_have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(response).to redirect_to(new_user_session_path)
    end

    it "sends nothing for an address without an account, but answers the same way" do
      expect { resend_to("niemand@example.org") }
        .to not_have_enqueued_mail(DeviseMailer, :confirmation_instructions)
        .and not_have_enqueued_mail(Mailer, :already_confirmed)

      expect(response).to redirect_to(new_user_session_path)
    end

    it "sends nothing to a blocked account" do
      create(:user, :unconfirmed, email: "gesperrt@example.org", hidden_at: Time.current)

      expect { resend_to("gesperrt@example.org") }
        .to not_have_enqueued_mail(DeviseMailer, :confirmation_instructions)
        .and not_have_enqueued_mail(Mailer, :already_confirmed)

      expect(response).to redirect_to(new_user_session_path)
    end

    # pins today's behaviour: a confirmed account with a pending address change gets both emails,
    # the link to the new address and the "already confirmed" notice to the current one
    it "sends the link to the new address and the notice to the current one while a change is pending" do
      user = create(:user, email: "alt@example.org")
      user.update!(email: "neu@example.org")

      expect { resend_to("alt@example.org") }
        .to confirmation_mail(user, { to: "neu@example.org" })
        .and have_enqueued_mail(Mailer, :already_confirmed).with(user)

      expect(user.reload.email).to eq "alt@example.org"
    end
  end

  describe "asking for a new password before the account is confirmed" do
    it "sends the confirmation link instead of a password link" do
      user = create(:user, :unconfirmed, email: "offen@example.org")

      expect { post user_password_path, params: { user: { email: "offen@example.org" }} }
        .to confirmation_mail(user)
        .and not_have_enqueued_mail(DeviseMailer, :reset_password_instructions)

      expect(response).to redirect_to(new_user_session_path)
    end
  end

  describe "changing the email address" do
    let(:user) { create(:user, email: "alt@example.org", password: password) }

    it "sends the link to the new address in the account settings" do
      login_as(user)

      expect do
        put user_registration_path, params: { user: { email: "neu@example.org", current_password: password }}
      end.to confirmation_mail(user, { to: "neu@example.org" })

      expect(user.reload.unconfirmed_email).to eq "neu@example.org"
    end

    it "sends nothing when the current password is wrong" do
      login_as(user)

      expect do
        put user_registration_path, params: {
          user: { email: "neu@example.org", current_password: "Falsch-123" }
        }
      end.not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(user.reload.unconfirmed_email).to be_nil
    end

    it "sends nothing when an administrator changes the address in /adm, it takes effect at once" do
      login_as(create(:administrator).user)

      expect { patch adm_user_path(user), params: { user: { email: "neu@example.org" }} }
        .not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(user.reload.email).to eq "neu@example.org"
    end
  end

  describe "the management backend opens an account for a citizen" do
    def open_account(email)
      login_as(create(:administrator).user)
      get management_sign_in_path
      post management_users_path, params: {
        user: { document_type: "1", document_number: "12345678Z", username: "Erika", email: email }
      }
    end

    it "sends the confirmation link, which leads to the form to choose a password" do
      expect { open_account("erika@example.org") }
        .to have_enqueued_mail(DeviseMailer, :confirmation_instructions).once

      expect(User.find_by!(email: "erika@example.org")).not_to be_confirmed
    end

    it "sends nothing when the account is opened without an address" do
      expect { open_account("") }.not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(User.find_by!(document_number: "12345678Z")).to be_confirmed
    end
  end

  describe "a login service" do
    let(:auth) do
      OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "uid-erika",
                             info: { first_name: "Erika", email: "erika@example.org" }.merge(verified_info),
                             extra: { raw_info: {}})
    end

    before do
      set_setting("feature.google_login", true)
      OmniAuth.config.mock_auth[:google_oauth2] = auth
    end

    after { OmniAuth.config.mock_auth[:google_oauth2] = nil }

    def account
      Identity.find_by!(provider: "google_oauth2", uid: "uid-erika").user
    end

    def finish_sign_up(user_params)
      patch do_finish_signup_path, params: { user: user_params }
    end

    context "when the service confirms the address" do
      let(:verified_info) { { email_verified: true } }

      it "sends nothing when the account is opened" do
        expect { get user_google_oauth2_omniauth_callback_path }
          .not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

        expect(account.registering_with_oauth).to be true
      end

      it "sends nothing when the sign-up is finished with the address of the service" do
        get user_google_oauth2_omniauth_callback_path

        expect { finish_sign_up(username: "Erika") }
          .not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

        expect(account.reload).to be_confirmed
        expect(account.username).to eq "Erika"
      end

      it "sends the link to another address entered when the sign-up is finished" do
        get user_google_oauth2_omniauth_callback_path

        expect { finish_sign_up(username: "Erika", email: "privat@example.org") }
          .to confirmation_mail(account, { to: "privat@example.org" })
          .and have_enqueued_mail(DeviseMailer, :confirmation_instructions).once

        expect(account.reload.unconfirmed_email).to eq "privat@example.org"
        expect(account.email).to eq "erika@example.org"
      end
    end

    context "when the service does not confirm the address" do
      let(:verified_info) { {} }

      it "sends nothing when the account is opened" do
        expect { get user_google_oauth2_omniauth_callback_path }
          .not_to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

        expect(account).not_to be_confirmed
      end

      it "sends the link when the sign-up is finished" do
        get user_google_oauth2_omniauth_callback_path

        expect { finish_sign_up(username: "Erika") }
          .to confirmation_mail(account)
          .and have_enqueued_mail(DeviseMailer, :confirmation_instructions).once

        expect(account.reload).not_to be_confirmed
      end

      # pins today's behaviour: the address change is held back for confirmation and the account
      # also gets the plain confirmation link, both to the new address
      it "sends the link twice to another address entered when the sign-up is finished" do
        get user_google_oauth2_omniauth_callback_path

        expect { finish_sign_up(username: "Erika", email: "privat@example.org") }
          .to confirmation_mail(account, { to: "privat@example.org" }).twice

        expect(account.reload.unconfirmed_email).to eq "privat@example.org"
      end
    end
  end
end
