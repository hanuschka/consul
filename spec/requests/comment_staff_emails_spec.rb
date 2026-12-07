require "rails_helper"

describe "Emails to the staff about a new comment", type: :request do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:phase) do
    create(:comment_phase, projekt: projekt, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:proposal) { create(:proposal, projekt_phase: create(:proposal_phase, projekt: projekt)) }
  let(:commenter) { create(:administrator).user }
  let!(:notified) { create(:administrator, user: create(:user, adm_email_on_new_comment: true)).user }
  let!(:silent) { create(:administrator, user: create(:user, adm_email_on_new_comment: false)).user }

  before { login_as(commenter) }

  def comment_on(commentable, body: "A thought on this")
    post comments_path, xhr: true, params: { comment: {
      commentable_type: commentable.class.base_class.name, commentable_id: commentable.id, body: body
    }}
  end

  def mail(action, to:)
    have_enqueued_mail(NotificationServiceMailer, action).with(to.id, anything)
  end

  describe "a comment in a comment phase" do
    it "mails the administrators who switched on emails for new comments" do
      expect { comment_on(phase) }.to mail(:new_comment, to: notified)

      expect(Comment.last).to have_attributes(commentable: phase, user: commenter)
    end

    it "does not mail administrators who left the switch off" do
      expect { comment_on(phase) }.not_to mail(:new_comment, to: silent)
    end

    it "does not send the email for comments on contributions" do
      expect { comment_on(phase) }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_contribution_comment)
    end
  end

  describe "a comment on a proposal" do
    it "mails the administrators who switched on emails for new comments" do
      expect { comment_on(proposal) }.to mail(:new_contribution_comment, to: notified)

      expect(Comment.last).to have_attributes(commentable: proposal, user: commenter)
    end

    it "does not mail administrators who left the switch off" do
      expect { comment_on(proposal) }.not_to mail(:new_contribution_comment, to: silent)
    end

    it "does not send the email for comments in a comment phase" do
      expect { comment_on(proposal) }.not_to have_enqueued_mail(NotificationServiceMailer, :new_comment)
    end
  end

  it "does not mail the person who wrote the comment" do
    commenter.update!(adm_email_on_new_comment: true)

    expect { comment_on(phase) }.not_to mail(:new_comment, to: commenter)
  end

  it "sends nothing when the comment is not saved" do
    expect { comment_on(phase, body: "") }.not_to have_enqueued_mail(NotificationServiceMailer)

    expect(Comment.count).to eq 0
  end
end
