require "rails_helper"

describe "Plain registration", type: :request do
  let(:email) { "neu@example.org" }
  let(:password) { "Aa12345678!" }

  let(:registration_params) do
    {
      user: {
        username: "Neue Nutzerin",
        email: email,
        password: password,
        password_confirmation: password,
        terms_data_storage: "1",
        terms_data_protection: "1",
        terms_general: "1"
      }
    }
  end

  before do
    set_setting("extra_fields.registration.extended", nil)
    set_setting("extra_fields.registration.check_documents", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def register(overrides = {})
    post user_registration_path, params: registration_params.deep_merge(user: overrides)
  end

  def sign_in_with(login, password)
    post user_session_path, params: { user: { login: login, password: password } }
  end

  def signed_in?
    get account_path
    !response.redirect?
  end

  describe "required input" do
    it "does not create an account without a username" do
      expect { register(username: "") }.not_to change(User, :count)
    end

    %i[terms_data_storage terms_data_protection].each do |consent|
      it "does not create an account when #{consent} is not ticked" do
        expect { register(consent => "0") }.not_to change(User, :count)
      end
    end
  end

  describe "malformed addresses" do
    %w[a..b@gmail.com .ab@gmail.com ab.@gmail.com].each do |malformed|
      it "refuses #{malformed} without creating an account or sending a mail" do
        expect { register(email: malformed) }.not_to have_enqueued_mail

        expect(User.find_by(email: malformed)).to be_nil
      end
    end

    it "accepts a single dot before the @" do
      register(email: "a.b@gmail.com")

      expect(User.find_by(email: "a.b@gmail.com")).to be_present
    end

    it "lets an existing account with such an address sign in and change its profile" do
      user = create(:user, password: password, password_confirmation: password)
      user.update_column(:email, "a..b@gmail.com")

      sign_in_with("a..b@gmail.com", password)

      expect(signed_in?).to be true
      expect(user.reload.update(username: "Neuer Name")).to be true
    end
  end

  describe "right after submitting" do
    it "does not sign the user in" do
      register

      expect(response).to redirect_to(users_sign_up_success_path)
      expect(signed_in?).to be false
    end
  end

  describe "before confirming" do
    it "cannot sign in" do
      register
      sign_in_with(email, password)

      expect(signed_in?).to be false
    end
  end

  describe "confirmation link" do
    let(:user) do
      register
      User.find_by(email: email)
    end

    it "confirms the account within three days, after which the user can sign in" do
      user.update_column(:confirmation_sent_at, 2.days.ago)

      get user_confirmation_path(confirmation_token: user.confirmation_token)
      sign_in_with(email, password)

      expect(user.reload).to be_confirmed
      expect(signed_in?).to be true
    end

    it "no longer confirms after three days and offers to send a new link" do
      user.update_column(:confirmation_sent_at, 4.days.ago)

      get user_confirmation_path(confirmation_token: user.confirmation_token)

      expect(user.reload).not_to be_confirmed
      expect(response.body).to include(I18n.t("devise_views.confirmations.new.submit"))
    end
  end
end
