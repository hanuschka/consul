require "rails_helper"

# Taking part as a guest in the window on the page the visitor is on (CON-3642).
describe "Taking part as a guest inside the window on the same page", type: :request do
  let(:browser) { { "HTTP_USER_AGENT" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Firefox/130.0" } }

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
  ensure
    InvisibleCaptcha.timestamp_enabled = true
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def open_window(params = {})
    get new_guest_user_registration_path(params.merge(format: :js)), xhr: true, headers: browser
  end

  def take_part
    post users_registrations_create_guest_path(format: :js), xhr: true, headers: browser
  end

  def sign_in_account
    password = "Aa12345678!"
    account = create(:user, password: password, password_confirmation: password)
    post user_session_path, params: { user: { login: account.email, password: password }}, headers: browser
  end

  it "answers the guest form for the window" do
    open_window

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/javascript"
    expect(response.body).to include("App.AuthWindow.show(")
    expect(response.body).to include("auth-window-title")
    expect(response.body).to include("auth-window_user_username")
    expect(response.body).to include("data-remote")
    expect(response.body).not_to include("auth-window-message")
  end

  it "makes the visitor a guest and sends them to the intended path" do
    open_window(intended_path: CGI.escape("/proposals?order=newest"))

    expect { take_part }.to change { User.where(guest: true).count }.by(1)

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/javascript"
    expect(response.body).to include('App.AuthWindow.proceed("/proposals?order=newest")')
    expect(session[:guest_user_id]).to start_with("guest_")
  end

  it "makes the visitor a guest and draws the page again without an intended path" do
    open_window
    take_part

    expect(response.body).to include("App.AuthWindow.proceed(null)")
    expect(session[:guest_user_id]).to start_with("guest_")
  end

  it "forgets the intended path of a window that was opened before" do
    open_window(intended_path: CGI.escape("/proposals"))
    open_window
    take_part

    expect(response.body).to include("App.AuthWindow.proceed(null)")
  end

  it "ignores a foreign intended path" do
    open_window(intended_path: CGI.escape("//evil.example/steal"))
    take_part

    expect(response.body).to include("App.AuthWindow.proceed(")
    expect(response.body).not_to include("evil.example")
  end

  it "does not leave the intended path behind for a later sign-in" do
    open_window(intended_path: CGI.escape("/proposals"))
    take_part

    expect(session[:auth_window_intended_path]).to be_nil
    expect(session["user_return_to"]).to be_nil
  end

  it "shows the form again when the guest account cannot be saved" do
    create(:user, username: "guest_taken", email: "guest_taken@example.com")
    allow(SecureRandom).to receive(:uuid).and_return("taken")
    open_window

    expect { take_part }.not_to change(User, :count)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("App.AuthWindow.show(")
    expect(response.body).to include("auth-window-message")
    expect(response.body).not_to include("App.AuthWindow.proceed(")
    expect(session[:guest_user_id]).to be_nil
  end

  it "offers the form again with a message when it was sent too fast" do
    InvisibleCaptcha.timestamp_enabled = true
    open_window

    expect { take_part }.not_to change(User, :count)

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/javascript"
    expect(response.body).to include("App.AuthWindow.show(")
    expect(response.body).to include("auth-window-message")
    expect(response.body).to include(I18n.t("invisible_captcha.timestamp_error_message"))
    expect(session[:guest_user_id]).to be_nil
    expect(session[:invisible_captcha_timestamp]).to be_present
  end

  it "draws the page again instead of the form when the visitor has an account session" do
    sign_in_account
    open_window

    expect(response.body).to eq "window.location.reload();"
  end

  it "draws the page again instead of a second guest when the visitor has an account session" do
    sign_in_account

    expect { take_part }.not_to change(User, :count)

    expect(response.body).to eq "window.location.reload();"
  end

  it "draws the page again when the visitor already is a guest" do
    take_part

    expect { take_part }.not_to change(User, :count)

    expect(response.body).to eq "window.location.reload();"
  end

  describe "the page without the window" do
    it "keeps its own form" do
      get new_guest_user_registration_path, headers: browser

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<h1>")
      expect(response.body).not_to include("auth-window-title")
      expect(response.body).not_to include("data-remote")
    end

    it "keeps redirecting after the guest was created" do
      get new_guest_user_registration_path(intended_path: CGI.escape("/proposals")), headers: browser
      post users_registrations_create_guest_path, headers: browser

      expect(response).to redirect_to("/proposals")
      expect(session[:guest_user_id]).to start_with("guest_")
    end
  end
end
