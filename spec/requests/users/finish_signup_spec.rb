require "rails_helper"

describe "Finishing an OAuth sign-up", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  context "user who is not registering with OAuth" do
    let(:user) { create(:user, username: "regular", password: "Aa12345678!") }

    before { login_as(user) }

    it "redirects the form to the home page" do
      get finish_signup_path

      expect(response).to redirect_to(root_path)
    end

    it "does not change the account" do
      patch do_finish_signup_path, params: { user: { username: "changed",
                                                     email: "changed@consul.dev",
                                                     password: "Bb98765432!",
                                                     password_confirmation: "Bb98765432!" } }

      expect(response).to redirect_to(root_path)
      user.reload
      expect(user.username).to eq "regular"
      expect(user.unconfirmed_email).to be_nil
      expect(user.valid_password?("Aa12345678!")).to be true
    end
  end

  context "user registering with OAuth" do
    let(:user) { create(:user, username: "pending", password: "Aa12345678!", registering_with_oauth: true) }

    before { login_as(user) }

    it "finishes the sign-up with a new username" do
      patch do_finish_signup_path, params: { user: { username: "finished" } }

      user.reload
      expect(user.username).to eq "finished"
      expect(user.registering_with_oauth).to be false
    end

    it "leaves the account unverified while the form is only opened" do
      user.update_columns(last_stork_level: "STORK-QAA-Level-3", first_name: "Erika", last_name: "Mustermann",
                          date_of_birth: Date.new(1964, 8, 12), plz: 51147)

      get finish_signup_path

      expect(response).to have_http_status(:ok)
      user.reload
      expect(user).not_to be_level_three_verified
      expect(user.registering_with_oauth).to be true
    end

    it "asks for the missing username in the frame, under one main heading" do
      user.update_columns(username: nil)

      get finish_signup_path

      page = Capybara.string(response.body)
      title = I18n.t("omniauth.finish_signup.title")
      expect(page).to have_title(/\A#{title} \|/)
      expect(page).to have_css(".auth-page-template--body > h1:first-child", text: title)
      expect(page).to have_css("label.auth-page-template--field-label[for='user_username']")
      expect(page).to have_css("#user_username[autocomplete='username']:not([placeholder])")
      expect(page.find("input[type='submit']")[:class].split).to match_array %w[button expanded]
      expect(page).to have_css(".sign-in--links a[data-turbo-method='delete']",
                               text: I18n.t("devise_views.users.registrations.new.cancel"))
    end

    it "ignores a password" do
      patch do_finish_signup_path, params: { user: { username: "finished",
                                                     password: "Bb98765432!",
                                                     password_confirmation: "Bb98765432!" } }

      expect(user.reload.valid_password?("Aa12345678!")).to be true
    end
  end
end
