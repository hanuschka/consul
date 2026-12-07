require "rails_helper"

describe "Signing in through a login service", type: :request do
  let(:services) do
    {
      google_oauth2: "google_login",
      facebook: "facebook_login",
      twitter: "twitter_login",
      wordpress_oauth2: "wordpress_login",
      kobil: "kobil_login"
    }
  end

  def auth_from(service, info: {}, raw_info: {})
    OmniAuth::AuthHash.new(
      provider: service.to_s,
      uid: "uid-erika",
      info: { first_name: "erika", last_name: "mustermann", email: "erika@example.org" }.merge(info),
      extra: { raw_info: raw_info }
    )
  end

  def log_in_through(service, **auth)
    OmniAuth.config.mock_auth[service] = auth_from(service, **auth)
    get public_send("user_#{service}_omniauth_callback_path")
  end

  def account_of(service)
    Identity.find_by!(provider: service.to_s, uid: "uid-erika").user
  end

  after { services.each_key { |service| OmniAuth.config.mock_auth[service] = nil } }

  describe "switches" do
    %i[google_oauth2 facebook twitter wordpress_oauth2 kobil].each do |service|
      it "does not offer #{service} while its switch is off" do
        set_setting("feature.#{services[service]}", nil)

        expect { log_in_through(service) }.to raise_error(ActionController::RoutingError)
        expect(User.count).to eq 0
      end

      it "creates an account through #{service} while its switch is on" do
        set_setting("feature.#{services[service]}", true)

        expect { log_in_through(service) }.to change(User, :count).by(1)
        expect(account_of(service)).to be_present
      end
    end
  end

  describe "a new account" do
    before { set_setting("feature.google_login", true) }

    it "is confirmed at once when the service confirms the email address" do
      log_in_through(:google_oauth2, info: { email_verified: true })

      expect(account_of(:google_oauth2).email).to eq "erika@example.org"
      expect(account_of(:google_oauth2)).to be_confirmed
    end

    it "stays unconfirmed when the service does not confirm the email address" do
      log_in_through(:google_oauth2)

      expect(account_of(:google_oauth2)).not_to be_confirmed
    end

    it "takes the first and last name from the service" do
      log_in_through(:google_oauth2, info: { email_verified: true })

      expect(account_of(:google_oauth2).first_name).to eq "Erika"
      expect(account_of(:google_oauth2).last_name).to eq "Mustermann"
    end

    it "has to finish the sign-up first" do
      log_in_through(:google_oauth2, info: { email_verified: true })

      expect(response).to redirect_to(finish_signup_path)
    end
  end

  describe "an email address that already has an account" do
    let!(:user) { create(:user, email: "erika@example.org") }

    before { set_setting("feature.google_login", true) }

    it "signs into that account when the service confirms the email address" do
      expect { log_in_through(:google_oauth2, info: { email_verified: true }) }.not_to change(User, :count)

      expect(account_of(:google_oauth2)).to eq user
      expect(controller.current_user).to eq user
    end

    it "does not sign into that account when the service does not confirm the email address" do
      expect { log_in_through(:google_oauth2) }.to change(User, :count).by(1)

      expect(account_of(:google_oauth2)).not_to eq user
      expect(account_of(:google_oauth2).email).to be_nil
      expect(account_of(:google_oauth2).oauth_email).to eq "erika@example.org"
    end
  end

  describe "KOBIL" do
    before { set_setting("feature.kobil_login", true) }

    it "takes the date of birth from the service" do
      log_in_through(:kobil, info: { email_verified: true }, raw_info: { birthdate: "1964-08-12" })

      expect(account_of(:kobil).date_of_birth.to_date).to eq Date.new(1964, 8, 12)
    end
  end
end
