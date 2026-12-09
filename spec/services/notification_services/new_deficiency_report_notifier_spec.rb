require "rails_helper"

describe NotificationServices::NewDeficiencyReportNotifier do
  include_context "with notification recipient tracking"

  let(:author) { create(:user) }
  let(:report) { create(:deficiency_report, author: author) }

  def notified_user_ids
    recipient_ids_of(:new_deficiency_report) { described_class.call(report.id) }
  end

  def administrator(flag: true)
    create(:administrator, user: create(:user, adm_email_on_new_deficiency_report: flag)).user
  end

  it "mails administrators who switched on emails for new deficiency reports" do
    notified = administrator
    silent = administrator(flag: false)

    ids = notified_user_ids

    expect(ids).to include notified.id
    expect(ids).not_to include silent.id
  end

  it "mails every deficiency report manager whatever their email switch says" do
    manager = create(:deficiency_report_manager, user: create(:user, adm_email_on_new_deficiency_report: false)).user

    expect(notified_user_ids).to include manager.id
  end

  it "does not mail moderators or other users" do
    moderator = create(:moderator, user: create(:user, adm_email_on_new_deficiency_report: true)).user
    other = create(:user, adm_email_on_new_deficiency_report: true)

    ids = notified_user_ids

    expect(ids).not_to include moderator.id
    expect(ids).not_to include other.id
  end

  it "mails a user who is administrator and deficiency report manager only once" do
    user = administrator
    create(:deficiency_report_manager, user: user)

    expect(notified_user_ids.count(user.id)).to eq 1
  end

  # pins today's behaviour: unlike the proposal notifier the author is not left out (new_deficiency_report_notifier.rb:17)
  it "mails an administrator who is the author of the report" do
    author_admin = create(:administrator, user: author).user
    author_admin.update!(adm_email_on_new_deficiency_report: true)

    expect(notified_user_ids).to include author.id
  end

  # pins today's behaviour: accounts that are not confirmed are not filtered out (new_deficiency_report_notifier.rb:17)
  it "mails a recipient whose account is not confirmed" do
    unconfirmed = administrator
    unconfirmed.update_column(:confirmed_at, nil)

    expect(notified_user_ids).to include unconfirmed.id
  end

  it "records a notification and an email activity for each user it mails" do
    notified = administrator

    described_class.call(report.id)

    expect(Notification.where(user: notified, notifiable: report)).to exist
    expect(Activity.where(user: notified, action: "email", actionable: report)).to exist
  end
end
