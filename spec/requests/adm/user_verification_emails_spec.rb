require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Verification emails triggered from the user list in /adm", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:person) do
    { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1),
      city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("extra_fields.registration.extended", nil)
  end

  # the accounts are created first, so that creating them does not ask the register already
  def register_answers(found:)
    set_setting("feature.melderegister", "active")
    allow_any_instance_of(RemoteCensusApi).to receive(:call)
      .and_return(instance_double(RemoteCensusApi::Response, valid?: found))
  end

  describe "verifying a user by hand" do
    def verify(user)
      patch verify_adm_user_path(user)
    end

    it "tells the user that the account is now verified" do
      user = create(:user, **person)
      login_as(admin)

      expect { verify(user) }.to have_enqueued_mail(Mailer, :manual_verification_confirmation).with(user)

      expect(user.reload.verified_at).to be_present
      expect(response).to redirect_to(adm_users_path)
    end

    # pins today's behaviour: there is no check whether the user was verified before
    it "mails again when an already verified user is verified once more" do
      user = create(:user, :verified, **person)
      login_as(admin)

      expect { verify(user) }.to have_enqueued_mail(Mailer, :manual_verification_confirmation).with(user)
    end

    it "sends nothing when another account already holds the same person data" do
      create(:user, :verified, **person, email: "erste@example.org").tap do |first|
        first.update_column(:unique_stamp, first.prepare_unique_stamp)
      end
      user = create(:user, **person, email: "zweite@example.org")
      login_as(admin)

      expect { verify(user) }.not_to have_enqueued_mail(Mailer, :manual_verification_confirmation)

      expect(user.reload.verified_at).to be_nil
      expect(flash[:alert]).to eq I18n.t("adm.users.flash.verify_failed")
    end

    it "sends nothing when the verification is removed" do
      user = create(:user, :verified, **person)
      login_as(admin)

      expect { patch unverify_adm_user_path(user) }
        .not_to have_enqueued_mail(Mailer, :manual_verification_confirmation)

      expect(user.reload.verified_at).to be_nil
    end

    it "sends nothing when somebody who is not an administrator tries it" do
      user = create(:user, **person)
      login_as(create(:user))

      expect { verify(user) }.not_to have_enqueued_mail(Mailer, :manual_verification_confirmation)

      expect(user.reload.verified_at).to be_nil
    end
  end

  describe "checking a user against the register again from the edit form" do
    def save_with_recheck(user)
      patch adm_user_path(user), params: { reverify: "1", user: { first_name: user.first_name }}
    end

    before { login_as(admin) }

    it "tells a verified user whom the register no longer finds that the verification was removed" do
      user = create(:user, :verified, **person)
      register_answers(found: false)

      expect { save_with_recheck(user) }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed).with(user.id)

      expect(user.reload.verified_at).to be_nil
    end

    it "tells an unverified user whom the register now finds that the account is verified" do
      user = create(:user, **person)
      register_answers(found: true)

      expect { save_with_recheck(user) }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded).with(user.id)

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing when the result does not change" do
      user = create(:user, :verified, **person)
      register_answers(found: true)

      expect { save_with_recheck(user) }
        .to not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)
        .and not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded)

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing while the register is switched off" do
      user = create(:user, :verified, **person)
      allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise("the register must not be asked")

      expect { save_with_recheck(user) }
        .to not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)
        .and not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded)

      expect(user.reload.verified_at).to be_present
      expect(response).to redirect_to(adm_users_path)
    end

    it "sends nothing when the box to check again is not ticked" do
      user = create(:user, :verified, **person)
      register_answers(found: false)

      expect { patch adm_user_path(user), params: { user: { first_name: "Erika" }} }
        .not_to have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)

      expect(user.reload.verified_at).to be_present
      expect(response).to redirect_to(adm_users_path)
    end
  end
end
