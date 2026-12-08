require "rails_helper"
require Rails.root.join("db/migrate/20261130163508_clean_up_unregistered_newsletter_subscribers")

describe CleanUpUnregisteredNewsletterSubscribers do
  let(:connection) { ActiveRecord::Base.connection }

  before do
    connection.remove_index :unregistered_newsletter_subscribers, :email, if_exists: true
  end

  def insert(email, confirmed: false, created_at: 1.day.ago)
    connection.select_value(<<~SQL)
      INSERT INTO unregistered_newsletter_subscribers (email, confirmed, created_at, updated_at)
      VALUES (#{connection.quote(email)}, #{connection.quote(confirmed)},
              #{connection.quote(created_at)}, #{connection.quote(created_at)})
      RETURNING id
    SQL
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  def stored
    connection.select_rows("SELECT id, email FROM unregistered_newsletter_subscribers ORDER BY id")
  end

  it "removes sign-ups that were not confirmed within 14 days" do
    insert("bot@example.org", created_at: 15.days.ago)
    pending = insert("pending@example.org", created_at: 13.days.ago)
    confirmed = insert("anna@example.org", confirmed: true, created_at: 1.year.ago)

    migrate

    expect(stored).to contain_exactly([pending, "pending@example.org"], [confirmed, "anna@example.org"])
  end

  it "keeps the confirmed entry of an address stored in different capitals" do
    insert("Guest@Example.org", created_at: 3.days.ago)
    confirmed = insert("guest@example.org", confirmed: true, created_at: 2.days.ago)
    insert(" GUEST@example.org", created_at: 1.day.ago)

    migrate

    expect(stored).to eq [[confirmed, "guest@example.org"]]
  end

  it "keeps the oldest entry when none of them is confirmed" do
    oldest = insert("Guest@Example.org", created_at: 3.days.ago)
    insert("guest@example.org", created_at: 1.day.ago)

    migrate

    expect(stored).to eq [[oldest, "guest@example.org"]]
  end

  it "stores every address in lower case and refuses a second entry afterwards" do
    insert("Lena@Example.org")

    migrate

    expect(stored.map(&:last)).to eq ["lena@example.org"]
    expect { insert("lena@example.org") }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "can run a second time" do
    insert("Lena@Example.org")

    migrate

    expect { migrate }.not_to raise_error
  end
end
