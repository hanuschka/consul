require "rails_helper"

describe "Session timeout", type: :request do
  let(:password) { "Aa12345678!" }
  let(:user) { create(:user, password: password) }

  def set_timeout(minutes)
    set_setting("extended_option.gdpr.devise_timeout_min", minutes)
  end

  def signed_in?
    get account_path
    !response.redirect?
  end

  before { set_timeout(nil) }

  describe "length" do
    it "is 30 minutes while nothing is set" do
      expect(User.timeout_in).to eq 30.minutes
    end

    it "is 30 minutes for a value below 1" do
      set_timeout("0")

      expect(User.timeout_in).to eq 30.minutes
    end

    it "follows the setting" do
      set_timeout("45")

      expect(User.timeout_in).to eq 45.minutes
    end
  end

  it "signs the user out after the time without activity" do
    login_as(user)

    freeze_time do
      expect(signed_in?).to be true

      travel 31.minutes
      get account_path

      expect(response).to redirect_to(account_path)
      follow_redirect!
      expect(response).to redirect_to(new_user_session_path)
    end
  end

  it "keeps the user signed in while there is activity" do
    login_as(user)

    freeze_time do
      expect(signed_in?).to be true

      travel 20.minutes
      expect(signed_in?).to be true

      travel 20.minutes
      expect(signed_in?).to be true
    end
  end

  it "waits longer when the setting is raised" do
    set_timeout("60")
    login_as(user)

    freeze_time do
      expect(signed_in?).to be true

      travel 45.minutes
      expect(signed_in?).to be true

      travel 61.minutes
      expect(signed_in?).to be false
    end
  end

  it "does not sign out a user who ticked 'remember me'" do
    post user_session_path, params: { user: { login: user.email, password: password, remember_me: "1" } }

    freeze_time do
      travel 31.minutes

      expect(signed_in?).to be true
    end
  end
end
