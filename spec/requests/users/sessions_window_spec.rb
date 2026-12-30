require "rails_helper"

describe "Signing in inside the window on the same page", type: :request do
  let(:password) { "Aa12345678!" }
  let!(:user) { create(:user, password: password, password_confirmation: password) }
  let(:browser) { { "HTTP_USER_AGENT" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Firefox/130.0" } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def open_window(params = {})
    get new_user_session_path(params.merge(format: :js)), xhr: true, headers: browser
  end

  def sign_in_with(login, password)
    post user_session_path(format: :js), params: { user: { login: login, password: password }},
                                         xhr: true, headers: browser
  end

  def signed_in?
    get account_path
    !response.redirect?
  end

  it "answers the sign-in form for the window" do
    open_window

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/javascript"
    expect(response.body).to include("App.AuthWindow.show(")
    expect(response.body).to include("auth-window-title")
    expect(response.body).to include("auth-window_user_login")
    expect(response.body).to include(I18n.t("custom.auth_window.failed"))
  end

  it "signs in and sends the visitor to the intended path" do
    open_window(intended_path: "/proposals?order=newest")
    sign_in_with(user.email, password)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('App.AuthWindow.proceed("/proposals?order=newest")')
    expect(signed_in?).to be true
  end

  it "signs in and draws the page again without an intended path" do
    open_window
    sign_in_with(user.email, password)

    expect(response.body).to include("App.AuthWindow.proceed(null)")
    expect(signed_in?).to be true
  end

  it "forgets the intended path of a window that was opened before" do
    open_window(intended_path: "/proposals")
    open_window
    sign_in_with(user.email, password)

    expect(response.body).to include("App.AuthWindow.proceed(null)")
  end

  it "ignores a foreign intended path" do
    open_window(intended_path: "//evil.example/steal")
    sign_in_with(user.email, password)

    expect(response.body).to include("App.AuthWindow.proceed(")
    expect(response.body).not_to include("evil.example")
  end

  it "does not leave the intended path behind for the next visit of the sign-in page" do
    open_window(intended_path: "/proposals")
    sign_in_with(user.email, password)
    delete destroy_user_session_path

    post user_session_path, params: { user: { login: user.email, password: password }}

    expect(response).not_to redirect_to("/proposals")
  end

  it "answers 401 with the message for a wrong password" do
    open_window
    sign_in_with(user.email, "falsch-Passwort1")

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).to eq I18n.t("devise.failure.invalid",
                                       authentication_keys: User.human_attribute_name(:login).downcase_first)
    expect(response.headers["WWW-Authenticate"]).to be_blank
    expect(signed_in?).to be false
  end

  it "answers 401 with the message for an unconfirmed account" do
    user.update_columns(confirmed_at: nil)

    open_window
    sign_in_with(user.email, password)

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).to eq I18n.t("devise.failure.unconfirmed")
    expect(signed_in?).to be false
  end

  it "reloads the page when the session is already signed in" do
    sign_in(user)

    open_window

    expect(response).to have_http_status(:ok)
    expect(response.body).to eq "window.location.reload();"
  end

  it "reloads the page when the form is sent from a session that is already signed in" do
    sign_in(user)

    sign_in_with(user.email, password)

    expect(response.body).to eq "window.location.reload();"
  end

  it "opens for a guest" do
    guest_phase = create(:voting_phase, active: true, user_status: "guest")
    get poll_path(create(:poll, projekt_phase: guest_phase)), headers: browser
    expect(session[:guest_user_id]).to be_present

    open_window

    expect(response.body).to include("App.AuthWindow.show(")
  end

  describe "other ways to take part" do
    let(:phase) { create(:proposal_phase, user_status: "guest") }

    it "offers the guest way and the SMS code where the phase allows them" do
      phase.settings.find_by!(key: "feature.general.sms_login").update!(value: "active")

      open_window(projekt_phase_id: phase.id, intended_path: "/proposals/new")

      expect(response.body).to include("dt-poll-gate--other")
      # Escaped twice, as in the notes: the controllers unescape the parameter once more.
      expect(response.body).to include("sign_in_guest?intended_path=%252Fproposals%252Fnew")
      expect(response.body).to include("sms_sign_in?intended_path=%252Fproposals%252Fnew")
      expect(response.body).to include("projekt_phase_id=#{phase.id}")
    end

    it "offers neither where the phase asks for an account" do
      phase.update!(user_status: "registered")

      open_window(projekt_phase_id: phase.id)

      expect(response.body).not_to include("dt-poll-gate--other")
      expect(response.body).not_to include("sign_in_guest")
      expect(response.body).not_to include("sms_sign_in")
    end

    it "offers neither without a phase" do
      open_window

      expect(response.body).not_to include("dt-poll-gate--other")
    end

    it "offers neither on the sign-in page" do
      get new_user_session_path(projekt_phase_id: phase.id)

      expect(response.body).not_to include("dt-poll-gate--other")
    end
  end

  it "keeps the page for a visit without JavaScript" do
    get new_user_session_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/html"
    expect(response.body).to include("<h1>#{I18n.t("devise_views.sessions.new.title")}</h1>")
    expect(response.body).to include('id="user_login"')
    expect(response.body).not_to include("auth-window")
  end

  it "keeps the redirect for a sign-in without JavaScript" do
    post user_session_path, params: { user: { login: user.email, password: password }}

    expect(response).to be_redirect
    expect(signed_in?).to be true
  end
end
