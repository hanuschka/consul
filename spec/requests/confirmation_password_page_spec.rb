require "rails_helper"

# An account that was created without a password (e.g. by the administration) sets one on
# the page behind the confirmation link. The page stands in the layout of the account pages.
describe "Setting a password after the confirmation link", type: :request do
  let(:user) do
    create(:user).tap do |user|
      user.update_columns(encrypted_password: "", confirmed_at: nil, confirmation_token: "token-of-the-mail")
    end
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def form
    page.at_css(".auth-page-template form")
  end

  it "shows the two fields in the layout of the account pages" do
    get user_confirmation_path(confirmation_token: user.confirmation_token)

    expect(response).to have_http_status(:ok)
    expect(page.at_css(".auth-page-template h1").text).to include(I18n.t("devise_views.confirmations.show.title"))
    expect(page.at_css(".auth-page-template").text).to include(user.email)
    expect(form.css("input[type=password]").map { |field| field["autocomplete"] }).to eq %w[new-password new-password]
    expect(form.css("label.auth-page-template--field-label").size).to eq 2
    expect(form.at_css("input[name=confirmation_token]")["value"]).to eq "token-of-the-mail"
  end

  it "comes back in the same layout with the summary when the password does not do" do
    patch update_user_confirmation_path,
          params: { confirmation_token: user.confirmation_token,
                    user: { password: "kurz", password_confirmation: "anders" }}

    expect(page.at_css(".auth-page-template #error_explanation")).to be_present
    expect(form.css("input[type=password]").size).to eq 2
    expect(user.reload.confirmed_at).to be_nil
  end

  it "sets the password, confirms the account and signs in" do
    patch update_user_confirmation_path,
          params: { confirmation_token: user.confirmation_token,
                    user: { password: "Aa12345678!", password_confirmation: "Aa12345678!" }}

    expect(response).to have_http_status(:redirect)
    expect(user.reload.confirmed_at).to be_present
    expect(user.valid_password?("Aa12345678!")).to be true
  end

  it "keeps the old page outside the new design" do
    allow(Setting).to receive(:new_design_enabled?).and_return(false)

    get user_confirmation_path(confirmation_token: user.confirmation_token)

    expect(response).to have_http_status(:ok)
    expect(page.at_css(".auth-page-template")).to be_nil
    expect(page.css("input[type=password]").size).to eq 2
  end
end
