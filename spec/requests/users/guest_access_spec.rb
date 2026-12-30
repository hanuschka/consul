require "rails_helper"

# A guest takes part without a name and without ticking consents: every page of a guest phase makes
# the visitor a guest on its own, and the guest link does the same with one click (CON-3642).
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

    it "turns the visitor into a guest on the page of a proposal" do
      proposal = create(:proposal, projekt_phase: create(:proposal_phase, active: true, user_status: "guest"))

      get proposal_path(proposal), headers: browser

      expect(session[:guest_user_id]).to start_with("guest_")
    end

    it "turns the visitor into a guest on the phase page of every module" do
      phase = create(:comment_phase, active: true, user_status: "guest")

      get page_path(phase.projekt.page.slug, projekt_phase_id: phase.id), headers: browser

      expect(session[:guest_user_id]).to start_with("guest_")
    end
  end

  describe "the guest link" do
    it "makes the visitor a guest with one click and leads to the intended path" do
      expect do
        get new_guest_user_registration_path(intended_path: CGI.escape("/proposals?order=newest")),
            headers: browser
      end.not_to change(User, :count)

      expect(response).to redirect_to("/proposals?order=newest")
      expect(session[:guest_user_id]).to start_with("guest_")
    end

    it "leads back to the page the visitor came from without an intended path" do
      get new_guest_user_registration_path,
          headers: browser.merge("HTTP_REFERER" => "http://www.example.com/debates")

      expect(response).to redirect_to("http://www.example.com/debates")
      expect(session[:guest_user_id]).to start_with("guest_")
    end

    it "does not lead to a foreign site" do
      get new_guest_user_registration_path(intended_path: CGI.escape("//evil.example/steal")),
          headers: browser.merge("HTTP_REFERER" => "https://evil.example/")

      expect(response.location).not_to include("evil.example")
    end

    it "keeps the guest the visitor already is" do
      get poll_path(poll), headers: browser
      key = session[:guest_user_id]

      get new_guest_user_registration_path, headers: browser

      expect(session[:guest_user_id]).to eq key
    end

    it "does not make a signed-in account a guest" do
      password = "Aa12345678!"
      account = create(:user, password: password, password_confirmation: password)
      post user_session_path, params: { user: { login: account.email, password: password }}, headers: browser

      get new_guest_user_registration_path, headers: browser

      expect(session[:guest_user_id]).to be_nil
    end

    it "draws the page again when it comes from a window" do
      get new_guest_user_registration_path(format: :js), xhr: true, headers: browser

      expect(response.body).to eq "window.location.reload();"
      expect(session[:guest_user_id]).to start_with("guest_")
    end

    it "ending the guest session forgets the guest in this browser" do
      get new_guest_user_registration_path, headers: browser

      delete destroy_guest_user_session_path, headers: browser

      expect(session[:guest_user_id]).to be_nil
    end
  end
end
