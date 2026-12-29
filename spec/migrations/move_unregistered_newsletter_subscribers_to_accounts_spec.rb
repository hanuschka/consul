require "rails_helper"
require Rails.root.join("db/migrate/20261208153510_move_unregistered_newsletter_subscribers_to_accounts")

describe MoveUnregisteredNewsletterSubscribersToAccounts do
  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  def subscribed_without_account(email, confirmed: true)
    UnregisteredNewsletterSubscriber.create!(email: email, confirmed: confirmed)
  end

  it "moves a confirmed entry to the account with the same address, whatever its capitals" do
    account = create(:user)
    account.update_column(:email, "Lena@Example.org")
    subscribed_without_account("lena@example.org")

    migrate

    expect(account.reload.newsletter).to be true
    expect(UnregisteredNewsletterSubscriber.count).to eq 0
  end

  it "removes an entry that was never confirmed without switching the newsletter on" do
    account = create(:user, email: "lena@example.org")
    subscribed_without_account("lena@example.org", confirmed: false)

    migrate

    expect(account.reload.newsletter).to be false
    expect(UnregisteredNewsletterSubscriber.count).to eq 0
  end

  it "keeps the entries of unconfirmed accounts and of addresses without an account" do
    unconfirmed_account = create(:user, :unconfirmed, email: "lena@example.org")
    subscribed_without_account("lena@example.org")
    subscribed_without_account("guest@example.org")

    migrate

    expect(unconfirmed_account.reload.newsletter).to be false
    expect(UnregisteredNewsletterSubscriber.pluck(:email))
      .to contain_exactly("lena@example.org", "guest@example.org")
  end
end
