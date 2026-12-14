require "rails_helper"

describe "Short pages around the account", type: :request do
  let(:page) { Capybara.string(response.body) }

  def expect_one_heading(text)
    expect(page).to have_css("h1", count: 1)
    expect(page).to have_css(".auth-page-template--body h1", text: text)
    expect(page).to have_title(/#{Regexp.escape(text)}/)
  end

  def expect_label_above(field, text)
    expect(page).to have_css("label.auth-page-template--field-label[for='#{field}']", text: text)
  end

  it "asks for the email address on the page for a forgotten password" do
    get new_user_password_path

    expect_one_heading(I18n.t("devise_views.passwords.new.title"))
    expect_label_above("user_email", I18n.t("activerecord.attributes.user.email"))
    expect(page).to have_button(I18n.t("devise_views.passwords.new.send_submit"), class: "expanded")
    expect(page).to have_link(I18n.t("devise_views.shared.links.login"), href: new_user_session_path)
  end

  it "names both fields on the page for a new password and lets a password manager suggest one" do
    get edit_user_password_path(reset_password_token: "abc")

    expect_one_heading(I18n.t("devise_views.passwords.edit.title"))
    expect_label_above("user_password", I18n.t("devise_views.passwords.edit.password_label"))
    expect_label_above("user_password_confirmation", I18n.t("devise_views.passwords.edit.password_confirmation_label"))
    expect(page).to have_css("input[type='password'][autocomplete='new-password']", count: 2)
    expect(page).to have_css("input[type='password'][placeholder]", count: 0)
    expect(page).to have_content(I18n.t("devise_views.passwords.edit.password_hint"))
    expect(page).to have_button(I18n.t("devise_views.passwords.edit.change_submit"), class: "expanded")
  end

  it "asks for the email address on the page that sends the confirmation again" do
    get new_user_confirmation_path

    expect_one_heading(I18n.t("devise_views.confirmations.new.title"))
    expect_label_above("user_email", I18n.t("activerecord.attributes.user.email"))
    expect(page).to have_button(I18n.t("devise_views.confirmations.new.submit"), class: "expanded")
  end

  it "leads back to the start page from the notice after registering" do
    get users_sign_up_success_path

    expect_one_heading(I18n.t("devise_views.users.registrations.success.title"))
    expect(page).to have_css(".auth-page-template--body p", count: 2)
    expect(page).to have_css(".auth-page-template--body b, .auth-page-template--body strong", count: 0)
    expect(page).to have_content(I18n.t("devise_views.users.registrations.success.thank_you"))
    expect(page).to have_content(I18n.t("devise_views.users.registrations.success.instructions_2"))
    expect(page).to have_link(I18n.t("devise_views.users.registrations.success.back_to_index"),
                              href: root_path, class: "button")
  end

  it "names the three fields on the page for an expired password" do
    password = "Aa12345678!"
    administrator = create(:administrator, user: create(:user, password: password)).user
    administrator.update_column(:password_changed_at, 13.months.ago)
    post user_session_path, params: { user: { login: administrator.email, password: password } }

    get user_password_expired_path

    expect_one_heading(I18n.t("devise.password_expired.expire_password"))
    expect_label_above("user_current_password", I18n.t("activerecord.attributes.user.current_password"))
    expect_label_above("user_password", I18n.t("devise.password_expired.new_password"))
    expect_label_above("user_password_confirmation", I18n.t("devise_views.passwords.edit.password_confirmation_label"))
    expect(page).to have_css("#user_current_password[autocomplete='current-password']")
    expect(page).to have_css("#user_password[autocomplete='new-password']")
    expect(page).to have_button(I18n.t("devise.password_expired.change_password"), class: "expanded")
  end
end
