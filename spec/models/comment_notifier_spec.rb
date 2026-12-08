require "rails_helper"

describe CommentNotifier do
  include ActiveJob::TestHelper

  let(:proposal_author) { create(:user) }
  let(:proposal) { create(:proposal, author: proposal_author) }
  let(:commenter) { create(:user) }

  def notify(comment)
    CommentNotifier.new(comment: comment).process
  end

  describe "a new comment on a contribution" do
    it "emails the contribution's author when they switched this on" do
      proposal_author.update!(email_on_comment: true)
      comment = create(:comment, commentable: proposal, user: commenter)

      expect { notify(comment) }.to have_enqueued_mail(Mailer, :comment)
    end

    it "still emails the contribution's author when they switched this off" do
      proposal_author.update!(email_on_comment: false)
      comment = create(:comment, commentable: proposal, user: commenter)

      expect { notify(comment) }.to have_enqueued_mail(Mailer, :comment)
    end

    it "does not email the author about a comment they wrote themselves" do
      proposal_author.update!(email_on_comment: true)
      comment = create(:comment, commentable: proposal, user: proposal_author)

      expect { notify(comment) }.not_to have_enqueued_mail(Mailer, :comment)
    end
  end

  describe "a reply to a comment" do
    let(:first_comment) { create(:comment, commentable: proposal, user: commenter) }

    it "emails the author of the comment answered when they switched this on" do
      commenter.update!(email_on_comment_reply: true)
      reply = create(:comment, commentable: proposal, parent: first_comment)

      expect { notify(reply) }.to have_enqueued_mail(Mailer, :reply)
    end

    it "does not email them when they switched this off" do
      commenter.update!(email_on_comment_reply: false)
      reply = create(:comment, commentable: proposal, parent: first_comment)

      expect { notify(reply) }.not_to have_enqueued_mail(Mailer, :reply)
    end

    it "does not send the contribution's author the comment email for a reply" do
      reply = create(:comment, commentable: proposal, parent: first_comment)

      expect { notify(reply) }.not_to have_enqueued_mail(Mailer, :comment)
    end

    it "always emails the contribution's author about a reply to their own comment" do
      proposal_author.update!(email_on_comment_reply: false)
      own_comment = create(:comment, commentable: proposal, user: proposal_author)
      reply = create(:comment, commentable: proposal, parent: own_comment, user: commenter)

      expect { notify(reply) }.to have_enqueued_mail(Mailer, :reply)
    end

    it "does not email anyone about a reply to their own comment" do
      commenter.update!(email_on_comment_reply: true)
      reply = create(:comment, commentable: proposal, parent: first_comment, user: commenter)

      expect { notify(reply) }.not_to have_enqueued_mail(Mailer, :reply)
    end
  end
end
