require "rails_helper"

# The emails a citizen gets when somebody comments on their contribution (comment)
# or answers one of their comments (reply).
describe "Emails to authors about new comments", type: :request do
  include ActiveJob::TestHelper

  def person(**switches)
    create(:administrator).user.tap { |user| user.update!(switches) }
  end

  let(:projekt) { create(:projekt) }
  let(:proposal_author) { person(email_on_comment: false, email_on_comment_reply: false) }
  let(:proposal) do
    create(:proposal, author: proposal_author, projekt_phase: create(:proposal_phase, projekt: projekt))
  end
  let(:commenter) { person }

  before { login_as(commenter) }

  def comment_on(commentable, body: "A thought on this", parent: nil)
    post comments_path, xhr: true, params: { comment: {
      commentable_type: commentable.class.base_class.name, commentable_id: commentable.id,
      body: body, parent_id: parent&.id
    }}
  end

  describe "a new comment on a contribution" do
    # pins today's behaviour: the author's switch "email me about comments" is not read
    it "mails the author of the contribution even though they switched comment emails off" do
      expect { comment_on(proposal) }.to have_enqueued_mail(Mailer, :comment).with(having_attributes(
        commentable: proposal, user: commenter
      ))

      expect(Comment.last).to have_attributes(commentable: proposal, user: commenter)
    end

    it "delivers the email to the author's address" do
      perform_enqueued_jobs { comment_on(proposal) }

      expect(ActionMailer::Base.deliveries.map(&:to)).to include [proposal_author.email]
    end

    it "does not mail the author about a comment they wrote on their own contribution" do
      login_as(proposal_author)

      expect { comment_on(proposal) }.not_to have_enqueued_mail(Mailer, :comment)

      expect(Comment.last).to have_attributes(commentable: proposal, user: proposal_author)
    end

    it "sends nothing when the comment is not saved" do
      expect { comment_on(proposal, body: "") }.not_to have_enqueued_mail(Mailer, :comment)

      expect(Comment.count).to eq 0
    end
  end

  describe "a comment in a comment phase" do
    let(:phase) do
      create(:comment_phase, projekt: projekt, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
    end

    # pins today's behaviour: a comment phase passes on the author of its project (the staff member
    # who created it in /adm), so the comment email is queued for them; building the email then fails
    # because the mailer has no address for a phase, and nothing is delivered
    it "queues the email for the author of the project, which then fails to build" do
      projekt.update!(author: person)

      expect { comment_on(phase) }.to have_enqueued_mail(Mailer, :comment).with(having_attributes(
        commentable: phase
      ))

      expect { perform_enqueued_jobs }.to raise_error(NoMethodError, /projekt_phase_url/)
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "queues nothing when the project has no author" do
      projekt.update!(author: nil)

      expect { comment_on(phase) }.not_to have_enqueued_mail(Mailer, :comment)

      expect(Comment.last).to have_attributes(commentable: phase, user: commenter)
    end
  end

  describe "the email for other kinds of commented items" do
    def notify_about_comment_on(item)
      author = person
      item.update_columns(author_id: author.id)
      comment = create(:comment, commentable: item.reload, user: commenter)

      perform_enqueued_jobs { CommentNotifier.new(comment: comment).process }
      author
    end

    %i[budget_investment poll deficiency_report idea].each do |factory|
      it "is delivered to the author of a #{factory.to_s.humanize.downcase}" do
        author = notify_about_comment_on(create(factory))

        expect(ActionMailer::Base.deliveries.map(&:to)).to include [author.email]
      end
    end

    # pins today's behaviour: the mailer has no link for a question of a question phase either, so
    # the email for the staff member who wrote the question fails while it is built
    it "fails to build for a question of a question phase" do
      question = create(:adm_projekt_question)
      question.update_columns(author_id: person.id)
      comment = create(:comment, commentable: question.reload, user: commenter)

      expect { CommentNotifier.new(comment: comment).process }.to have_enqueued_mail(Mailer, :comment)

      expect { perform_enqueued_jobs }.to raise_error(NoMethodError, /projekt_question_url/)
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  describe "a reply to a comment" do
    let(:other_citizen) { person(email_on_comment_reply: true) }
    let!(:first_comment) { create(:comment, commentable: proposal, user: other_citizen) }

    it "mails the author of the answered comment when they switched reply emails on" do
      expect { comment_on(proposal, parent: first_comment) }
        .to have_enqueued_mail(Mailer, :reply).with(having_attributes(parent_id: first_comment.id))

      expect(Comment.last.parent).to eq first_comment
    end

    it "does not mail the author of the answered comment when they switched reply emails off" do
      other_citizen.update!(email_on_comment_reply: false)

      expect { comment_on(proposal, parent: first_comment) }.not_to have_enqueued_mail(Mailer, :reply)

      expect(Comment.last.parent).to eq first_comment
    end

    it "always mails the author of the contribution about a reply to their own comment" do
      own_comment = create(:comment, commentable: proposal, user: proposal_author)

      expect { comment_on(proposal, parent: own_comment) }
        .to have_enqueued_mail(Mailer, :reply).with(having_attributes(parent_id: own_comment.id))

      expect(Comment.last.parent).to eq own_comment
    end

    it "does not mail anyone who answers their own comment" do
      login_as(other_citizen)

      expect { comment_on(proposal, parent: first_comment) }.not_to have_enqueued_mail(Mailer, :reply)

      expect(Comment.last).to have_attributes(parent_id: first_comment.id, user: other_citizen)
    end

    it "does not send the comment email to the author of the contribution for a reply" do
      expect { comment_on(proposal, parent: first_comment) }.not_to have_enqueued_mail(Mailer, :comment)

      expect(Comment.last.parent).to eq first_comment
    end
  end
end
