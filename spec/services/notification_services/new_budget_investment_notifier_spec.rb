require "rails_helper"

describe NotificationServices::NewBudgetInvestmentNotifier do
  include_context "with notification recipient tracking"

  let(:projekt) { create(:projekt) }
  let(:author) { create(:user) }
  let(:budget) do
    create(:budget, :with_heading, projekt_phase: create(:budget_phase, projekt: projekt))
  end
  let(:investment) { create(:budget_investment, heading: budget.heading, author: author) }

  def notified_user_ids
    recipient_ids_of(:new_budget_investment) { described_class.call(investment.id) }
  end

  def administrator(flag: true)
    create(:administrator, user: create(:user, adm_email_on_new_budget_investment: flag)).user
  end

  def projekt_manager_of(projekt, *permissions, flag: true)
    user = create(:user, adm_email_on_new_budget_investment: flag)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    user
  end

  it "mails administrators who switched on emails for new investments" do
    notified = administrator
    silent = administrator(flag: false)

    ids = notified_user_ids

    expect(ids).to include notified.id
    expect(ids).not_to include silent.id
  end

  # pins today's behaviour: unlike new proposals, moderators are not notified about new investments
  it "does not mail moderators" do
    moderator = create(:moderator, user: create(:user, adm_email_on_new_budget_investment: true)).user

    expect(notified_user_ids).not_to include moderator.id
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

  it "does not mail project managers who switched off emails for new investments" do
    not_notified = projekt_manager_of(projekt, :get_notifications, flag: false)

    expect(notified_user_ids).not_to include not_notified.id
  end

  it "does not mail the author of the investment" do
    author_admin = create(:administrator, user: author).user
    author_admin.update!(adm_email_on_new_budget_investment: true)

    expect(notified_user_ids).not_to include author.id
  end

  it "does not mail users whose account is not confirmed" do
    unconfirmed = administrator
    unconfirmed.update_column(:confirmed_at, nil)

    expect(notified_user_ids).not_to include unconfirmed.id
  end

  it "mails an administrator who is also a project manager only once" do
    user = administrator
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, :get_notifications, projekt: projekt, projekt_manager: manager)

    expect(notified_user_ids.count(user.id)).to eq 1
  end

  it "records a notification and an email activity for each user it mails" do
    notified = administrator

    described_class.call(investment.id)

    expect(Notification.where(user: notified, notifiable: investment)).to exist
    expect(Activity.where(user: notified, action: "email", actionable: investment)).to exist
  end
end
