require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails sent by the form a citizen uses to get verified", type: :request do
  include ActiveJob::TestHelper

  let(:form) do
    { first_name: "Erika", last_name: "Muster", gender: "female",
      "date_of_birth(1i)" => "1980", "date_of_birth(2i)" => "5", "date_of_birth(3i)" => "1",
      city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5",
      terms_data_storage: "1", terms_data_protection: "1", terms_general: "1" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("extra_fields.verification.check_documents", nil)
  end

  def send_form(fields = form)
    post residence_path, params: { residence: fields }
  end

  def register_answers(found:)
    set_setting("feature.melderegister", "active")
    allow_any_instance_of(RemoteCensusApi).to receive(:call)
      .and_return(instance_double(RemoteCensusApi::Response, valid?: found))
  end

  def failure_mails
    not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)
      .and not_have_enqueued_mail(Mailer, :user_verification_failed)
  end

  describe "without the register, an administrator checks the data by hand" do
    let(:user) { create(:user) }

    it "tells every administrator who asked for it that a request is waiting" do
      wants_mail = create(:user, adm_email_on_new_manual_verification: true)
      create(:administrator, user: wants_mail)
      create(:administrator, user: create(:user, adm_email_on_new_manual_verification: false))
      login_as(user)

      expect { send_form }
        .to have_enqueued_mail(NotificationServiceMailer, :new_manual_verification_request)
        .with(wants_mail.id, user.id).once

      expect(user.reload.first_name).to eq "Erika"
      expect(response).to redirect_to(account_path)
    end

    it "sends nothing when the form is incomplete" do
      create(:administrator, user: create(:user, adm_email_on_new_manual_verification: true))
      login_as(user)

      expect { send_form(form.merge(terms_general: "0")) }
        .to not_have_enqueued_mail(NotificationServiceMailer, :new_manual_verification_request)
        .and failure_mails

      expect(user.reload.first_name).not_to eq "Erika"
      expect(response).to have_http_status(:ok)
    end
  end

  describe "with the register switched on" do
    it "tells an unverified citizen whom the register does not find that the check failed" do
      user = create(:user)
      register_answers(found: false)
      login_as(user)

      expect { send_form }.to have_enqueued_mail(Mailer, :user_verification_failed).with(user)

      expect(user.reload.verified_at).to be_nil
      expect(FailedCensusCall.where(user: user).count).to eq 1
    end

    it "tells a verified citizen whom the register no longer finds that the verification was removed" do
      user = create(:user, :verified)
      register_answers(found: false)
      login_as(user)

      expect { send_form }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed).with(user.id)
        .and not_have_enqueued_mail(Mailer, :user_verification_failed)

      expect(user.reload.verified_at).to be_nil
    end

    it "sends none of these emails when the register finds the citizen" do
      user = create(:user)
      create(:administrator, user: create(:user, adm_email_on_new_manual_verification: true))
      register_answers(found: true)
      login_as(user)

      expect { send_form }
        .to failure_mails
        .and not_have_enqueued_mail(NotificationServiceMailer, :new_manual_verification_request)

      expect(user.reload.verified_at).to be_present
    end

    # pins today's behaviour: any error in the form counts as a failed check, also an unticked box,
    # and the register is not asked at all
    it "tells the citizen that the check failed when only a box was not ticked" do
      user = create(:user)
      register_answers(found: true)
      login_as(user)

      expect { send_form(form.merge(terms_general: "0")) }
        .to have_enqueued_mail(Mailer, :user_verification_failed).with(user)

      expect(FailedCensusCall.where(user: user)).to be_empty
    end

    # pins today's behaviour: a verified citizen who sends the form again with an error loses the verification
    it "removes the verification of a verified citizen when only a box was not ticked" do
      user = create(:user, :verified)
      register_answers(found: true)
      login_as(user)

      expect { send_form(form.merge(terms_general: "0")) }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed).with(user.id)

      expect(user.reload.verified_at).to be_nil
    end

    it "keeps the verification and counts no failed attempt when the register cannot be reached" do
      user = create(:user, :verified)
      set_setting("feature.melderegister", "active")
      allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise(RemoteCensusApi::Unavailable)
      login_as(user)

      expect { send_form }.to failure_mails

      expect(response).to have_http_status(:ok)
      message = I18n.t("custom.verification.residence.create.flash.register_unavailable")
      expect(response.body).to include message
      expect(user.reload.verified_at).to be_present
      expect(FailedCensusCall.where(user: user)).to be_empty
    end

    it "sends nothing while the account is locked after too many attempts" do
      user = create(:user)
      Lock.create!(user: user, tries: Lock.max_tries, locked_until: 1.day.from_now)
      register_answers(found: false)
      login_as(user)

      expect { send_form }.not_to have_enqueued_mail(Mailer, :user_verification_failed)

      expect(response).to redirect_to(account_path)
    end
  end
end
