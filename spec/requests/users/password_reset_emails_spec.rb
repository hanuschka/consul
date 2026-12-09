require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails with a link to set a new password", type: :request do
  include ActiveJob::TestHelper

  let(:password) { "Aa12345678!" }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def reset_mail(user)
    have_enqueued_mail(DeviseMailer, :reset_password_instructions).with(user, anything, {})
  end

  describe "the forgotten password form" do
    def ask_for(address)
      post user_password_path, params: { user: { email: address }}
    end

    it "sends the password link to a confirmed account, in the background" do
      user = create(:user, email: "erika@example.org")

      expect { ask_for("erika@example.org") }.to reset_mail(user)

      expect(user.reload.reset_password_token).to be_present
      expect(response).to redirect_to(new_user_session_path)
    end

    it "sends nothing for an address without an account, but answers the same way" do
      expect { ask_for("niemand@example.org") }
        .not_to have_enqueued_mail(DeviseMailer, :reset_password_instructions)

      expect(response).to redirect_to(new_user_session_path)
    end

    it "sends nothing to a blocked account" do
      user = create(:user, email: "gesperrt@example.org", hidden_at: Time.current)

      expect { ask_for("gesperrt@example.org") }
        .not_to have_enqueued_mail(DeviseMailer, :reset_password_instructions)

      expect(user.reload.reset_password_token).to be_nil
      expect(response).to redirect_to(new_user_session_path)
    end

    it "sends the confirmation link instead to an account that is not confirmed yet" do
      user = create(:user, :unconfirmed, email: "offen@example.org")

      expect { ask_for("offen@example.org") }
        .to not_have_enqueued_mail(DeviseMailer, :reset_password_instructions)
        .and have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(user.reload.reset_password_token).to be_nil
    end

    # pins today's behaviour: the check for an unconfirmed account compares the address as typed,
    # the password lookup ignores capitals, so a capitalised address gets the password link
    it "sends the password link to an unconfirmed account when the address is typed with capitals" do
      user = create(:user, :unconfirmed, email: "offen@example.org")

      expect { ask_for("Offen@Example.org") }
        .to reset_mail(user)
        .and not_have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(user.reload).not_to be_confirmed
    end
  end

  describe "the management backend" do
    let(:admin) { create(:administrator).user }

    def open_managed_account(user)
      login_as(admin)
      get management_sign_in_path
      post check_management_document_verifications_path, params: {
        document_verification: { document_type: user.document_type, document_number: user.document_number }
      }
    end

    it "sends the password link to the verified citizen the desk is serving" do
      citizen = create(:user, :verified, document_type: "1", document_number: "12345678Z")
      open_managed_account(citizen)

      expect { get reset_password_management_account_path }.to reset_mail(citizen)

      expect(response).to redirect_to(management_account_path)
    end

    it "sends nothing for a citizen who is not verified" do
      citizen = create(:user, document_type: "1", document_number: "12345678Z")
      open_managed_account(citizen)

      expect { get reset_password_management_account_path }
        .not_to have_enqueued_mail(DeviseMailer, :reset_password_instructions)

      expect(response).to redirect_to(management_document_verifications_path)
    end
  end

  describe "Devise emails that are switched off" do
    let(:user) { create(:user, email: "erika@example.org", password: password) }

    it "sends no password_change notice when the password is changed in the account" do
      login_as(user)
      new_password = "Bb98765432!"

      expect do
        put user_registration_path, params: {
          user: { password: new_password, password_confirmation: new_password, current_password: password }
        }
      end.not_to have_enqueued_mail(DeviseMailer, :password_change)

      expect(user.reload.valid_password?(new_password)).to be true
    end

    it "sends no email_changed notice when an administrator changes the address" do
      login_as(create(:administrator).user)

      expect { patch adm_user_path(user), params: { user: { email: "neu@example.org" }} }
        .not_to have_enqueued_mail(DeviseMailer, :email_changed)

      expect(user.reload.email).to eq "neu@example.org"
    end
  end
end
