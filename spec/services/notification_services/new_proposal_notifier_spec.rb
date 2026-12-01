require "rails_helper"

describe NotificationServices::NewProposalNotifier do
  include_context "with notification recipient tracking"

  let(:projekt) { create(:projekt) }
  let(:author) { create(:user) }
  let(:proposal) do
    create(:proposal, author: author, projekt_phase: create(:proposal_phase, projekt: projekt))
  end

  def notified_user_ids
    recipient_ids_of(:new_proposal) { described_class.call(proposal.id) }
  end

  def administrator(flag: true)
    create(:administrator, user: create(:user, adm_email_on_new_proposal: flag)).user
  end

  def moderator(flag: true)
    create(:moderator, user: create(:user, adm_email_on_new_proposal: flag)).user
  end

  def projekt_manager_of(projekt, *permissions, flag: true)
    user = create(:user, adm_email_on_new_proposal: flag)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    user
  end

  it "mails administrators who switched on emails for new proposals" do
    notified = administrator
    silent = administrator(flag: false)

    ids = notified_user_ids

    expect(ids).to include notified.id
    expect(ids).not_to include silent.id
  end

  it "mails moderators who switched on emails for new proposals" do
    notified = moderator
    silent = moderator(flag: false)

    ids = notified_user_ids

    expect(ids).to include notified.id
    expect(ids).not_to include silent.id
  end

  it "mails project managers of the projekt who may get notifications" do
    notified = projekt_manager_of(projekt, :get_notifications)

    expect(notified_user_ids).to include notified.id
  end

  it "does not mail project managers without the permission to get notifications" do
    not_notified = projekt_manager_of(projekt, :manage)

    expect(notified_user_ids).not_to include not_notified.id
  end

  it "does not mail project managers of another projekt" do
    not_notified = projekt_manager_of(create(:projekt), :get_notifications)

    expect(notified_user_ids).not_to include not_notified.id
  end

  it "does not mail project managers who switched off emails for new proposals" do
    not_notified = projekt_manager_of(projekt, :get_notifications, flag: false)

    expect(notified_user_ids).not_to include not_notified.id
  end

  # pins today's behaviour: only an assignment counts, manage_all_projekts alone does not
  it "does not mail project managers who manage all projekts but have no assignment" do
    user = create(:user, adm_email_on_new_proposal: true)
    create(:projekt_manager, :manage_all, user: user)

    expect(notified_user_ids).not_to include user.id
  end

  it "does not mail the author of the proposal" do
    author_admin = create(:administrator, user: author).user
    author_admin.update!(adm_email_on_new_proposal: true)

    expect(notified_user_ids).not_to include author.id
  end

  it "does not mail users whose account is not confirmed" do
    unconfirmed = administrator
    unconfirmed.update_column(:confirmed_at, nil)

    expect(notified_user_ids).not_to include unconfirmed.id
  end

  it "mails a user with several roles only once" do
    user = administrator
    create(:moderator, user: user)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, :get_notifications, projekt: projekt, projekt_manager: manager)

    expect(notified_user_ids.count(user.id)).to eq 1
  end

  it "records a notification and an email activity for each user it mails" do
    notified = administrator

    described_class.call(proposal.id)

    expect(Notification.where(user: notified, notifiable: proposal)).to exist
    expect(Activity.where(user: notified, action: "email", actionable: proposal)).to exist
  end
end
