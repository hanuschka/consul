require "rails_helper"

describe "Guest access", type: :request do
  let(:browser) { { "HTTP_USER_AGENT" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Firefox/130.0" } }
  let(:guest_phase) { create(:voting_phase, active: true, user_status: "guest") }
  let(:poll) { create(:poll, projekt_phase: guest_phase) }

  describe "opening a guest phase without an account" do
    it "turns the visitor into a guest without any form" do
      get poll_path(poll), headers: browser

      expect(session[:guest_user_id]).to start_with("guest_")
    end

    it "does not store a guest account just for looking" do
      poll

      expect { get poll_path(poll), headers: browser }.not_to change(User, :count)
    end

    it "does not turn bots into guests" do
      get poll_path(poll), headers: { "HTTP_USER_AGENT" => "Googlebot/2.1" }

      expect(session[:guest_user_id]).to be_nil
    end

    it "does not turn visitors of a phase for registered users into guests" do
      registered_phase = create(:voting_phase, active: true, user_status: "registered")
      registered_poll = create(:poll, projekt_phase: registered_phase)

      get poll_path(registered_poll), headers: browser

      expect(session[:guest_user_id]).to be_nil
    end
  end

  describe "signing in as a guest via the guest link" do
    around do |example|
      InvisibleCaptcha.timestamp_enabled = false
      example.run
      InvisibleCaptcha.timestamp_enabled = true
    end

    it "creates a guest account for the browser session" do
      expect { post users_registrations_create_guest_path, headers: browser }.to change(User, :count).by(1)

      guest = User.last
      expect(guest).to be_guest
      expect(session[:guest_user_id]).to be_present
      expect(guest.email).to eq("#{session[:guest_user_id]}@example.com")
    end

    it "ending the guest session keeps the guest account but forgets it in this browser" do
      post users_registrations_create_guest_path, headers: browser

      expect { delete destroy_guest_user_session_path, headers: browser }.not_to change(User, :count)
      expect(session[:guest_user_id]).to be_nil
    end
  end
end
