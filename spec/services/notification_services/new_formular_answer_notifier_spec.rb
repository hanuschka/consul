require "rails_helper"

describe NotificationServices::NewFormularAnswerNotifier do
  include_context "with notification recipient tracking"

  let(:projekt) { create(:projekt) }
  let(:phase) { create(:formular_phase, projekt: projekt) }
  let(:submitter) { create(:user) }
  let(:formular_answer) do
    FormularAnswer.create!(formular: phase.formular, answers: {}, submitter_id: submitter.id)
  end

  def notified_user_ids
    recipient_ids_of(:new_formular_answer) { described_class.call(formular_answer.id) }
  end

  def administrator(flag: true)
    create(:administrator, user: create(:user, adm_email_on_new_formular_answer: flag)).user
  end

  def moderator(flag: true)
    create(:moderator, user: create(:user, adm_email_on_new_formular_answer: flag)).user
  end

  def projekt_manager_of(projekt, *permissions, flag: true)
    user = create(:user, adm_email_on_new_formular_answer: flag)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    user
  end

  it "mails nobody when no staff member switched on emails for new form entries" do
    administrator(flag: false)
    moderator(flag: false)
    projekt_manager_of(projekt, :get_notifications, flag: false)

    expect(notified_user_ids).to be_empty
  end

  it "mails administrators and moderators who switched on emails for new form entries" do
    notified = [administrator, moderator]

    expect(notified_user_ids).to match_array notified.map(&:id)
  end

  it "mails project managers of the projekt who may get notifications" do
    notified = projekt_manager_of(projekt, :get_notifications)

    expect(notified_user_ids).to eq [notified.id]
  end

  it "does not mail project managers without the permission to get notifications" do
    projekt_manager_of(projekt, :manage)

    expect(notified_user_ids).to be_empty
  end

  it "does not mail project managers of another projekt" do
    projekt_manager_of(create(:projekt), :get_notifications)

    expect(notified_user_ids).to be_empty
  end

  it "does not mail the person who submitted the form" do
    create(:administrator, user: submitter)
    submitter.update!(adm_email_on_new_formular_answer: true)

    expect(notified_user_ids).to be_empty
  end

  it "does not mail users whose account is not confirmed" do
    administrator.update_column(:confirmed_at, nil)

    expect(notified_user_ids).to be_empty
  end

  it "mails a user with several roles only once" do
    user = administrator
    create(:moderator, user: user)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, :get_notifications, projekt: projekt, projekt_manager: manager)

    expect(notified_user_ids).to eq [user.id]
  end
end
