require "rails_helper"

describe "Changing the email address", type: :request do
  let(:password) { "Aa12345678!" }
  let(:user) { create(:user, email: "alt@example.org", password: password) }

  def change_email_to(address, current_password: password)
    put user_registration_path, params: { user: { email: address, current_password: current_password } }
  end

  before { login_as(user) }

  it "keeps the old address until the new one is confirmed" do
    change_email_to("neu@example.org")

    user.reload
    expect(user.email).to eq "alt@example.org"
    expect(user.unconfirmed_email).to eq "neu@example.org"
  end

  it "sends a confirmation link" do
    expect { change_email_to("neu@example.org") }
      .to have_enqueued_mail(DeviseMailer, :confirmation_instructions)
  end

  it "switches to the new address once the confirmation link is opened" do
    change_email_to("neu@example.org")

    get user_confirmation_path(confirmation_token: user.reload.confirmation_token)

    user.reload
    expect(user.email).to eq "neu@example.org"
    expect(user.unconfirmed_email).to be_nil
  end

  it "refuses the change without the current password" do
    change_email_to("neu@example.org", current_password: "falsch-Passwort1")

    user.reload
    expect(user.email).to eq "alt@example.org"
    expect(user.unconfirmed_email).to be_nil
  end
end
