require "rails_helper"

describe "Sign-in page", type: :request do
  let(:page) { Capybara.string(response.body) }

  it "carries its name as the one heading of the page" do
    get new_user_session_path

    expect(page).to have_css("h1", count: 1)
    expect(page).to have_css(".auth-page-template--body h1", text: I18n.t("devise_views.sessions.new.title"))
  end

  it "shows the name and the text of the municipality next to the form, in one card" do
    get new_user_session_path

    expect(page).to have_css(".auth-page-template--card .auth-page-template--legend", text: Setting["org_name"])
    expect(page).to have_css(".auth-page-template--card .auth-page-template--legend",
                             text: I18n.t("custom.users.shared.auth_page.legend"))
    expect(page).to have_css(".auth-page-template--card .auth-page-template--form-section form.sign-in--form")
  end

  it "puts the checkbox and the way to a new password between the password and the button" do
    get new_user_session_path

    form = page.find("form.sign-in--form")
    order = form.all("#user_login, #user_password, #user_remember_me, a.sign-in--forgot, input[type='submit']")
                .map { |element| element[:id].presence || element[:class] }

    expect(order).to eq ["user_login", "user_password", "user_remember_me", "sign-in--forgot", "button expanded"]
    expect(form).to have_css("label", text: I18n.t("devise_views.sessions.new.remember_me"))
    expect(form).to have_link(I18n.t("devise_views.shared.links.new_password"), href: new_user_password_path)
  end

  it "keeps the ways to register and to a new activation mail" do
    get new_user_session_path

    expect(page).to have_css(".auth-page-template--hint a[href='/users/sign_up']")
    expect(page).to have_link(I18n.t("devise_views.shared.links.new_confirmation"), href: new_user_confirmation_path)
  end

  describe "password managers" do
    it "may fill the password on the sign-in page" do
      get new_user_session_path

      expect(page).to have_css("#user_password[autocomplete='current-password']")
    end

    it "may suggest a new password on the registration page" do
      get new_user_registration_path

      expect(page).to have_css("#user_password[autocomplete='new-password']")
    end

    it "stay out of a password field that a view does not name as one of the two" do
      form = ActionView::Base.empty.form_with(model: User.new, url: "/", builder: ConsulFormBuilder) do |f|
        f.password_field(:password) + f.password_field(:password_confirmation, autocomplete: "one-time-code")
      end

      expect(Capybara.string(form)).to have_css("input[type='password'][autocomplete='off']", count: 2)
    end
  end

  describe "other sign-in services" do
    before do
      %w[twitter_login facebook_login google_login wordpress_login kobil_login].each do |service|
        Setting["feature.#{service}"] = true
      end
    end

    it "shows one button per service, each with the name of the service" do
      get new_user_session_path

      expect(page).to have_css(".oauth-logins--grid a.button", count: 5)
      { twitter: "twitter", facebook: "facebook", google: "google_oauth2", wordpress: "wordpress_oauth2" }.each do |button, service|
        expect(page).to have_css(".oauth-logins--grid a.button-#{button}[data-method='post']",
                                 text: I18n.t("omniauth.#{service}.name"))
      end
    end

    it "shows the dark KOBIL logo, which can be read on the white button" do
      get new_user_session_path

      expect(page).to have_css("a.button-kobil img.kobil-logo[alt='#{I18n.t("omniauth.kobil.name")}']")
      expect(page).not_to have_css("img[src*='kobil_logo_white']")
    end
  end
end
