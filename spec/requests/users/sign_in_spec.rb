require "rails_helper"

describe "Signing in", type: :request do
  let(:password) { "Aa12345678!" }
  let!(:user) { create(:user, password: password, password_confirmation: password) }

  def sign_in_with(login, password)
    post user_session_path, params: { user: { login: login, password: password } }
  end

  def signed_in?
    get account_path
    !response.redirect?
  end

  it "does not lock the account after many failed attempts" do
    25.times { sign_in_with(user.email, "falsch-Passwort1") }
    sign_in_with(user.email, password)

    expect(signed_in?).to be true
  end

  it "answers a reset request for an unknown address exactly like one for a known address" do
    post user_password_path, params: { user: { email: user.email } }
    known_notice = flash[:notice]

    post user_password_path, params: { user: { email: "unbekannt@example.org" } }

    expect(flash[:notice]).to eq(known_notice)
  end
end
