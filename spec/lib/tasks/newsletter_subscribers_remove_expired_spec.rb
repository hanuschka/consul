require "rails_helper"

describe "newsletter_subscribers:remove_expired" do
  let(:task) { Rake::Task["newsletter_subscribers:remove_expired"] }

  before { task.reenable }

  it "deletes sign-ups not confirmed within 14 days and keeps the others" do
    expired = UnregisteredNewsletterSubscriber.create!(email: "bot@example.org", created_at: 15.days.ago)
    pending = UnregisteredNewsletterSubscriber.create!(email: "pending@example.org", created_at: 13.days.ago)
    confirmed = UnregisteredNewsletterSubscriber.create!(email: "anna@example.org", confirmed: true,
                                                         created_at: 1.year.ago)

    unknown = UnregisteredNewsletterSubscriber.create!(email: "unknown@example.org", created_at: 15.days.ago)
    unknown.update_column(:confirmed, nil)

    task.invoke

    expect(UnregisteredNewsletterSubscriber.exists?(unknown.id)).to be false

    expect(UnregisteredNewsletterSubscriber.where(id: [expired.id, pending.id, confirmed.id]))
      .to contain_exactly(pending, confirmed)
  end
end
