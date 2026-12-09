require "rails_helper"

describe "Notification settings through the link in an email", type: :request do
  let(:user) do
    create(:user, email: "lena@example.org").tap do |user|
      user.update_columns(newsletter: true, subscriptions_token: "token-from-the-email")
    end
  end

  def switch_newsletter_off(token)
    patch subscriptions_path(token: token), params: { user: { newsletter: "0" } }
  end

  it "switches the newsletter off without signing in" do
    switch_newsletter_off(user.subscriptions_token)

    expect(user.reload.newsletter).to be false
    expect(response).to redirect_to(edit_subscriptions_path(token: "token-from-the-email"))
  end

  it "changes nothing with a wrong token", :show_exceptions do
    user

    switch_newsletter_off("wrong")

    expect(user.reload.newsletter).to be true
    expect(response).to have_http_status(:not_found)
  end

  it "leaves no subscription made without an account behind for the same address" do
    UnregisteredNewsletterSubscriber.create!(email: "lena@example.org", confirmed: true)

    switch_newsletter_off(user.subscriptions_token)

    expect(user.reload.newsletter).to be false
    expect(UnregisteredNewsletterSubscriber.count).to eq 0
  end
end
