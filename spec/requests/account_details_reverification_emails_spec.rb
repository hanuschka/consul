require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails after a citizen changes the personal data in the account", type: :request do
  include ActiveJob::TestHelper

  let(:person) do
    { first_name: "Erika", last_name: "Muster", gender: "female", date_of_birth: Date.new(1980, 5, 1),
      city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5" }
  end
  let(:new_data) do
    { first_name: "Erika", last_name: "Beispiel", city_name: "Siegburg", plz: "53721",
      street_name: "Lindenweg", street_number: "9", street_number_extension: "" }
  end
  let(:not_in_list) do
    { form_registered_address_city_id: "0", form_registered_address_street_id: "",
      form_registered_address_id: "" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("extra_fields.registration.extended", true)
  end

  # the accounts are created first, so that creating them does not ask the register already
  def register_answers(found:)
    set_setting("feature.melderegister", "active")
    allow_any_instance_of(RemoteCensusApi).to receive(:call)
      .and_return(instance_double(RemoteCensusApi::Response, valid?: found))
  end

  def register_is_off
    set_setting("feature.melderegister", nil)
    allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise("the register must not be asked")
  end

  def save_details(fields = new_data)
    patch update_details_account_path, params: { user: fields, **not_in_list }
  end

  def failed_mail(user)
    have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed).with(user.id)
  end

  def succeeded_mail(user)
    have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded).with(user.id)
  end

  def no_reverification_mail
    not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)
      .and not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded)
  end

  describe "with the register switched on" do
    it "tells a verified citizen whom the register no longer finds that the verification was removed" do
      user = create(:user, :verified, **person)
      register_answers(found: false)
      login_as(user)

      expect { save_details }.to failed_mail(user).once

      expect(user.reload.last_name).to eq "Beispiel"
      expect(user.verified_at).to be_nil
      expect(response).to redirect_to(account_path)
    end

    it "tells an unverified citizen whom the register now finds that the account is verified" do
      user = create(:user, **person)
      register_answers(found: true)
      login_as(user)

      expect { save_details }.to succeeded_mail(user).once

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing when a verified citizen is found again with the new data" do
      user = create(:user, :verified, **person)
      register_answers(found: true)
      login_as(user)

      expect { save_details }.to no_reverification_mail

      expect(user.reload.last_name).to eq "Beispiel"
      expect(user.verified_at).to be_present
    end

    it "sends nothing when an unverified citizen is still not found" do
      user = create(:user, **person)
      register_answers(found: false)
      login_as(user)

      expect { save_details }.to no_reverification_mail

      expect(user.reload.verified_at).to be_nil
    end

    it "saves the new data unverified and says so when the register cannot be reached" do
      user = create(:user, :verified, **person)
      set_setting("feature.melderegister", "active")
      allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise(RemoteCensusApi::Unavailable)
      login_as(user)

      expect { save_details }.to no_reverification_mail

      expect(user.reload.last_name).to eq "Beispiel"
      expect(user.verified_at).to be_nil
      expect(response).to redirect_to(account_path)
      expect(flash[:alert]).to eq I18n.t("custom.verification.residence.create.flash.saved_without_check")
    end

    it "sends nothing and keeps the verification when the new data cannot be saved" do
      create(:user, username: "taken", **person)
      user = create(:user, :verified, **person)
      register_answers(found: false)
      login_as(user)

      expect { save_details(new_data.merge(username: "taken")) }.to no_reverification_mail

      expect(user.reload.last_name).to eq "Muster"
      expect(user.verified_at).to be_present
      expect(user.reverify).to be true
    end
  end

  describe "with the register switched off" do
    it "removes the verification without asking the register and sends nothing" do
      user = create(:user, :verified, **person)
      register_is_off
      login_as(user)

      expect { save_details }.to no_reverification_mail

      expect(user.reload.last_name).to eq "Beispiel"
      expect(user.verified_at).to be_nil
    end
  end

  describe "an organisation" do
    it "gets no email and stays verified, the request fails on the second response" do
      user = create(:user, :verified, **person)
      Organization.create!(user: user, name: "Heimatverein Musterstadt", responsible_name: "Erika Muster")
      register_answers(found: false)
      login_as(user)

      expect { save_details }.to raise_error(AbstractController::DoubleRenderError)
        .and no_reverification_mail

      expect(user.reload.verified_at).to be_present
    end
  end

  # The form is only offered with the extended registration. The action answers "not found" first but
  # does not stop there, so a hand-made request still saves the data, checks the register and mails.
  describe "while the extended registration is switched off" do
    it "still saves, checks the register and mails, then fails on the second response" do
      user = create(:user, :verified, **person)
      set_setting("extra_fields.registration.extended", nil)
      register_answers(found: false)
      login_as(user)

      expect { save_details }.to raise_error(AbstractController::DoubleRenderError)
        .and failed_mail(user)

      expect(user.reload.last_name).to eq "Beispiel"
      expect(user.verified_at).to be_nil
    end
  end
end
