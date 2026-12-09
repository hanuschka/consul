require "rails_helper"

describe "Emails to the followers of a proposal about a message from its author", type: :request do
  include_context "with notification recipient tracking"

  let(:author) { create(:user) }
  let(:proposal) { create(:proposal, author: author) }
  let!(:follower) { create(:user).tap { |user| proposal.follows.create!(user: user) } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ActionMailer::Base.deliveries.clear
    login_as(author)
  end

  def send_message(title: "New date for the meeting", body: "We moved the meeting to Thursday.")
    post proposal_notifications_path, params: { proposal_notification: {
      title: title, body: body, proposal_id: proposal.id
    }}
  end

  def recipients
    recipient_ids_of(:new_proposal_notification) { send_message }
  end

  def follow(user)
    user.tap { proposal.follows.create!(user: user) }
  end

  describe "the author sends a message" do
    it "mails the followers of the proposal" do
      expect(recipients).to eq [follower.id]

      message = ProposalNotification.last
      expect(message).to have_attributes(proposal: proposal, author: author)
      expect(response).to redirect_to(messages_proposal_dashboard_path(proposal))
    end

    it "delivers the message to the follower's address right away" do
      send_message

      expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[follower.email]]
    end

    it "does not mail users who do not follow the proposal" do
      outsider = create(:user)
      follower_of_another_proposal = create(:user)
      create(:proposal).follows.create!(user: follower_of_another_proposal)

      expect(recipients).not_to include(outsider.id, follower_of_another_proposal.id)
    end

    it "does not mail the author, even when he follows the proposal" do
      follow(author)

      expect(recipients).to eq [follower.id]
    end

    it "does not mail followers whose account is not confirmed" do
      unconfirmed = follow(create(:user, :unconfirmed))

      expect(recipients).not_to include unconfirmed.id
      expect(ProposalNotification.last.proposal).to eq proposal
    end

    # pins today's behaviour: the user switch for these emails is not consulted
    it "mails followers who switched off emails about proposal notifications" do
      silent = follow(create(:user, email_on_proposal_notification: false))

      expect(recipients).to contain_exactly(follower.id, silent.id)
    end

    # pins today's behaviour: the phase setting only hides the button, the action itself does not check it
    it "mails the followers although the phase does not offer the proposal notifications tab" do
      expect(proposal.projekt_phase.feature?("resource.enable_proposal_notifications_tab")).to be_falsey

      expect(recipients).to eq [follower.id]
    end
  end

  describe "the minimum interval between two messages" do
    it "is 3 days by default" do
      expect(Setting["proposal_notification_minimum_interval_in_days"].to_i).to eq 3
    end

    it "mails nobody about a second message within the interval" do
      create(:notification_proposal_notification, proposal: proposal, created_at: 2.days.ago)

      expect(recipients).to be_empty
      expect(response).to have_http_status(:ok)
      expect(proposal.notifications.count).to eq 1
    end

    it "mails the followers again once the interval has passed" do
      create(:notification_proposal_notification, proposal: proposal, created_at: 4.days.ago)

      expect(recipients).to eq [follower.id]
      expect(proposal.notifications.count).to eq 2
    end
  end

  it "mails nobody when the message has no text" do
    expect(recipients_of_blank_message).to be_empty
    expect(response).to have_http_status(:ok)
    expect(ProposalNotification.count).to eq 0
  end

  it "mails nobody when somebody other than the author tries to send a message" do
    login_as(create(:user))

    expect(recipients).to be_empty
    expect(response).to redirect_to(root_path)
    expect(ProposalNotification.count).to eq 0
  end

  it "mails nobody when an administrator who is not the author tries to send a message" do
    login_as(create(:administrator).user)

    expect(recipients).to be_empty
    expect(response).to redirect_to(root_path)
    expect(ProposalNotification.count).to eq 0
  end

  describe "large numbers of followers", :delay_jobs do
    before do
      allow_any_instance_of(NotificationServices::NewProposalNotificationNotifier)
        .to receive(:batch_size).and_return(1)
    end

    it "queues the mails in batches, 10 minutes apart by default" do
      follow(create(:user))

      send_message

      jobs = Delayed::Job.where(queue: "notifications").order(:run_at)
      expect(jobs.map(&:handler)).to all(include("new_proposal_notification"))
      expect(jobs.size).to eq 2
      expect(jobs.last.run_at - jobs.first.run_at).to be_within(1.second).of(10.minutes)
    end
  end

  def recipients_of_blank_message
    recipient_ids_of(:new_proposal_notification) { send_message(body: "") }
  end
end
