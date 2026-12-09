require "rails_helper"

describe NotificationServices::NewCommentNotifier, "recipients" do
  include ActiveJob::TestHelper

  let(:phase) { create(:comment_phase, active: true) }

  def notified_ids(comment)
    ids = []
    allow(NotificationServiceMailer).to receive(:new_comment).and_wrap_original do |original, user_id, comment_id|
      ids << user_id
      original.call(user_id, comment_id)
    end
    NotificationServices::NewCommentNotifier.call(comment.id)
    ids
  end

  def project_manager_of(projekt, *permissions)
    user = create(:user, adm_email_on_new_comment: true)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    user
  end

  it "emails administrators who switched on emails for new comments" do
    admin = create(:administrator).user
    admin.update!(adm_email_on_new_comment: true)
    silent_admin = create(:administrator).user
    silent_admin.update!(adm_email_on_new_comment: false)

    ids = notified_ids(create(:comment, commentable: phase))

    expect(ids).to include(admin.id)
    expect(ids).not_to include(silent_admin.id)
  end

  it "emails project managers of the projekt only with the permission to get notifications" do
    notified = project_manager_of(phase.projekt, :get_notifications)
    not_notified = project_manager_of(phase.projekt, :manage)

    ids = notified_ids(create(:comment, commentable: phase))

    expect(ids).to include(notified.id)
    expect(ids).not_to include(not_notified.id)
  end

  it "never emails the person who wrote the comment" do
    author = create(:administrator).user
    author.update!(adm_email_on_new_comment: true)

    expect(notified_ids(create(:comment, commentable: phase, user: author))).not_to include(author.id)
  end
end
