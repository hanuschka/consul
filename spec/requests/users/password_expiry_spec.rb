require "rails_helper"

describe "Password expiry", type: :request do
  let(:password) { "Aa12345678!" }
  let(:administrator) { create(:administrator, user: create(:user, password: password)).user }

  def sign_in_as(user, password_age:)
    user.update_column(:password_changed_at, password_age.ago)
    post user_session_path, params: { user: { login: user.email, password: password } }
  end

  it "sends an administrator whose password is older than a year to the change page" do
    sign_in_as(administrator, password_age: 13.months)

    get account_path

    expect(response).to redirect_to(user_password_expired_path)
  end

  it "leaves an administrator with a younger password alone" do
    sign_in_as(administrator, password_age: 11.months)

    get account_path

    expect(response).to have_http_status(:ok)
  end

  it "lets the administrator continue after choosing a new password" do
    sign_in_as(administrator, password_age: 13.months)

    put user_password_expired_path, params: {
      user: { current_password: password, password: "Neu-Passwort9", password_confirmation: "Neu-Passwort9" }
    }
    get account_path

    expect(response).to have_http_status(:ok)
  end

  it "never expires the password of a citizen" do
    sign_in_as(create(:user, password: password), password_age: 5.years)

    get account_path

    expect(response).to have_http_status(:ok)
  end

  it "never expires the password of a projekt manager" do
    manager = create(:projekt_manager, :manage_all, user: create(:user, password: password)).user
    sign_in_as(manager, password_age: 5.years)

    get account_path

    expect(response).to have_http_status(:ok)
  end
end
