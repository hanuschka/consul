require "rails_helper"

describe "Sign-in and sign-out", type: :request do
  let(:password) { "Aa12345678!" }
  let!(:user) { create(:user, username: "ErikaMuster", email: "erika@example.org", password: password) }

  def sign_in_with(login, password, **extra)
    post user_session_path, params: { user: { login: login, password: password, **extra } }
  end

  def signed_in?
    get account_path
    !response.redirect?
  end

  describe "login name" do
    it "accepts the email address in any case" do
      sign_in_with("Erika@Example.ORG", password)

      expect(signed_in?).to be true
    end

    it "accepts the username" do
      sign_in_with("ErikaMuster", password)

      expect(signed_in?).to be true
    end

    it "does not accept the username in a different case" do
      sign_in_with("erikamuster", password)

      expect(signed_in?).to be false
    end
  end

  describe "after signing in" do
    it "goes to the page named in the link to the sign-in page" do
      get new_user_session_path, params: { intended_path: "/proposals" }
      sign_in_with(user.email, password)

      expect(response).to redirect_to("/proposals")
    end
  end

  describe "signing out" do
    it "returns to the last visited page" do
      sign_in_with(user.email, password)
      get "/proposals"

      delete destroy_user_session_path

      expect(response).to redirect_to("/proposals")
    end

    it "goes to the home page when the address of the last visited page contains 'management'" do
      sign_in_with(user.email, password)
      get "/proposals", params: { search: "management" }

      delete destroy_user_session_path

      expect(response).to redirect_to(root_path)
    end

    it "ends 'remember me' on every device" do
      sign_in_with(user.email, password, remember_me: "1")
      expect(user.reload.remember_created_at).to be_present

      delete destroy_user_session_path

      expect(user.reload.remember_created_at).to be_nil
    end
  end
end
