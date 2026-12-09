require "rails_helper"

describe "Account confirmation link", type: :request do
  let(:password) { "Bb98765432!" }
  let(:new_password_params) { { password: password, password_confirmation: password } }

  def signed_in?
    get account_path

    !response.redirect?
  end

  def create_passwordless_account(confirmation_sent_at: Time.current)
    user = create(:user, :unconfirmed)
    user.update_columns(encrypted_password: "", confirmation_sent_at: confirmation_sent_at)
    user
  end

  it "lets an account opened without a password choose one and signs it in" do
    user = create_passwordless_account

    patch update_user_confirmation_path,
      params: { confirmation_token: user.confirmation_token, user: new_password_params }

    expect(user.reload).to be_confirmed
    expect(user.valid_password?(password)).to be true
    expect(signed_in?).to be true
  end

  it "saves no password and offers a new link when the link is older than three days" do
    user = create_passwordless_account(confirmation_sent_at: 4.days.ago)

    patch update_user_confirmation_path,
      params: { confirmation_token: user.confirmation_token, user: new_password_params }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(user.reload).not_to be_confirmed
    expect(user.encrypted_password).to be_blank
  end

  it "offers a new link when the submitted token is unknown" do
    patch update_user_confirmation_path,
      params: { confirmation_token: "outdated", user: new_password_params }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(I18n.t("devise_views.confirmations.new.submit"))
  end

  it "never sets a password on an account without a token when the token is missing" do
    phone_user = User.find_or_create_by_phone!("+491711234567")

    patch update_user_confirmation_path,
      params: { user: new_password_params.merge(email: "fremd@example.org") }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(phone_user.reload.email).to be_nil
    expect(phone_user.encrypted_password).to be_blank
    expect(signed_in?).to be false
  end

  it "shows no account's password form when the link carries no token" do
    User.find_or_create_by_phone!("+491711234567")

    get user_confirmation_path

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include(I18n.t("devise_views.confirmations.new.submit"))
  end
end
