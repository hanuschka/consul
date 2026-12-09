require "rails_helper"

describe NotificationServices::NewProjektNotifier do
  include_context "with notification recipient tracking"

  let(:projekt) { create(:projekt) }

  def notified_user_ids
    recipient_ids_of(:new_projekt) { described_class.call(projekt) }
  end

  def projekt_manager_of(projekt, *permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  it "mails the projekt managers of the projekt who may review it" do
    reviewer = projekt_manager_of(projekt, :review)

    expect { described_class.call(projekt) }
      .to have_enqueued_mail(NotificationServiceMailer, :new_projekt).with(reviewer.id, projekt.id)
  end

  it "does not mail projekt managers of the projekt without the permission to review" do
    manager = projekt_manager_of(projekt, :manage, :get_notifications)

    expect(notified_user_ids).not_to include manager.id
  end

  it "does not mail reviewers of another projekt" do
    reviewer = projekt_manager_of(create(:projekt), :review)

    expect(notified_user_ids).not_to include reviewer.id
  end

  it "does not mail administrators" do
    administrator = create(:administrator).user

    expect(notified_user_ids).not_to include administrator.id
  end

  it "mails nobody when the projekt has no reviewer" do
    expect { described_class.call(projekt) }
      .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt)
  end

  # pins today's behaviour: unlike the other notifiers this one does not check the account
  it "mails a reviewer whose account is not confirmed" do
    reviewer = projekt_manager_of(projekt, :review)
    reviewer.update_column(:confirmed_at, nil)

    expect(notified_user_ids).to include reviewer.id
  end

  it "records a notification and an email activity for each reviewer" do
    reviewer = projekt_manager_of(projekt, :review)

    described_class.call(projekt)

    expect(Notification.where(user: reviewer, notifiable: projekt)).to exist
    expect(Activity.where(user: reviewer, action: "email", actionable: projekt)).to exist
  end
end
