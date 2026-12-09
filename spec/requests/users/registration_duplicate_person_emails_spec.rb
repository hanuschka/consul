require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails when somebody signs up as a person who already has an account", type: :request do
  include ActiveJob::TestHelper

  let(:email) { "lena.neu@example.org" }
  let(:sign_up_fields) do
    { username: "Lena Vogt", email: email, password: "Aa12345678!", password_confirmation: "Aa12345678!",
      terms_data_storage: "1", terms_data_protection: "1", terms_general: "1",
      first_name: "Lena", last_name: "Vogt", gender: "female", date_of_birth: "1990-05-01",
      city_name: "München", plz: "80331", street_name: "Marienplatz", street_number: "1" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("extra_fields.registration.extended", true)
    set_setting("extra_fields.registration.check_documents", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def sign_up(changes = {})
    post user_registration_path, params: { user: sign_up_fields.merge(changes) }
  end

  def existing_person(**attributes)
    build(:user, email: "lena.alt@example.org", unique_stamp: "lena_vogt_1990_05_01_80331", **attributes)
      .tap { |user| user.save!(validate: false) }
  end

  def stamp_mails
    not_have_enqueued_mail(Mailer, :existing_stamp_notify_existing_user)
      .and not_have_enqueued_mail(Mailer, :existing_stamp_notify_new_user)
  end

  it "warns the existing account and the new address, and opens no account" do
    existing = existing_person

    expect { sign_up }
      .to have_enqueued_mail(Mailer, :existing_stamp_notify_existing_user).with(existing)
      .and have_enqueued_mail(Mailer, :existing_stamp_notify_new_user).with(email)

    expect(User.find_by(email: email)).to be_nil
  end

  it "sends neither email when no account belongs to the same person" do
    existing_person

    expect { sign_up(plz: "80333") }.to stamp_mails

    expect(User.find_by(email: email)).to be_present
  end

  it "sends neither email for an account of the same person that was never verified" do
    existing_person(unique_stamp: nil, first_name: "Lena", last_name: "Vogt",
                    date_of_birth: Date.new(1990, 5, 1), plz: "80331")

    expect { sign_up }.to stamp_mails

    expect(User.find_by(email: email)).to be_present
  end

  it "sends neither email when the form is not valid" do
    existing_person

    expect { sign_up(terms_general: "0") }.to stamp_mails

    expect(User.find_by(email: email)).to be_nil
    expect(response).to have_http_status(:ok)
  end

  it "only sends the confirmation link again when an unconfirmed account already holds the address" do
    existing_person
    waiting = build(:user, :unconfirmed, email: email).tap { |user| user.save!(validate: false) }

    expect { sign_up }
      .to stamp_mails
      .and have_enqueued_mail(DeviseMailer, :confirmation_instructions).with(waiting, anything, {})

    expect(response).to redirect_to(new_user_registration_path)
  end
end
