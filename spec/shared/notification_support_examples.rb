shared_context "with notification recipient tracking" do
  include ActiveJob::TestHelper

  def recipient_ids_of(mail_action)
    ids = []
    allow(NotificationServiceMailer).to receive(mail_action).and_wrap_original do |original, user_id, *rest|
      ids << user_id
      original.call(user_id, *rest)
    end
    yield
    ids
  end
end

shared_examples "a notifier of the projekt's subscribers" do
  include_context "with notification recipient tracking"

  let!(:subscriber) do
    create(:user).tap { |user| ProjektSubscription.follow!(user: user, projekt: projekt) }
  end

  it "mails the subscribers of the projekt" do
    expect(recipient_ids_of(mail_action) { notify }).to eq [subscriber.id]
  end

  it "does not mail users who never followed the projekt" do
    outsider = create(:user)

    expect(recipient_ids_of(mail_action) { notify }).not_to include outsider.id
  end

  it "does not mail users who unfollowed the projekt" do
    former_subscriber = create(:user)
    ProjektSubscription.follow!(user: former_subscriber, projekt: projekt)
    ProjektSubscription.unfollow!(user: former_subscriber, projekt: projekt)

    expect(recipient_ids_of(mail_action) { notify }).not_to include former_subscriber.id
  end

  it "does not mail subscribers whose account is not confirmed" do
    unconfirmed = create(:user)
    ProjektSubscription.follow!(user: unconfirmed, projekt: projekt)
    unconfirmed.update_column(:confirmed_at, nil)

    expect(recipient_ids_of(mail_action) { notify }).not_to include unconfirmed.id
  end

  it "does not mail subscribers of other projekts" do
    other_subscriber = create(:user)
    ProjektSubscription.follow!(user: other_subscriber, projekt: create(:projekt))

    expect(recipient_ids_of(mail_action) { notify }).not_to include other_subscriber.id
  end

  it "records a notification and an email activity for each subscriber" do
    notify

    expect(Notification.where(user: subscriber)).to exist
    expect(Activity.where(user: subscriber, action: "email")).to exist
  end
end
