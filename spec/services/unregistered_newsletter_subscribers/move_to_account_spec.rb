require "rails_helper"

describe UnregisteredNewsletterSubscribers::MoveToAccount do
  let(:user) { create(:user, email: "lena@example.org") }

  it "switches the newsletter on in the account and removes the confirmed entry" do
    user
    UnregisteredNewsletterSubscriber.create!(email: "lena@example.org", confirmed: true)

    described_class.call(user)

    expect(user.reload.newsletter).to be true
    expect(UnregisteredNewsletterSubscriber.count).to eq 0
  end

  it "removes an entry that was never confirmed without switching the newsletter on" do
    user
    UnregisteredNewsletterSubscriber.create!(email: "lena@example.org")

    described_class.call(user)

    expect(user.reload.newsletter).to be false
    expect(UnregisteredNewsletterSubscriber.count).to eq 0
  end

  it "leaves the entries of other addresses alone" do
    user
    UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

    described_class.call(user)

    expect(user.reload.newsletter).to be false
    expect(UnregisteredNewsletterSubscriber.pluck(:email)).to eq ["guest@example.org"]
  end
end
