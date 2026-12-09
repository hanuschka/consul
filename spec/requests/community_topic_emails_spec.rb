require "rails_helper"

describe "Emails to the staff about a new topic in a community", type: :request do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:proposal) { create(:proposal, projekt_phase: create(:proposal_phase, projekt: projekt)) }
  let(:community) { proposal.community }
  let(:citizen) { create(:user) }
  let!(:notified_admin) { create(:administrator, user: create(:user, adm_email_on_new_topic: true)).user }
  let!(:silent_admin) { create(:administrator, user: create(:user, adm_email_on_new_topic: false)).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def open_topic(in_community: community, title: "Ideas for the playground")
    post community_topics_path(in_community), params: { topic: {
      title: title, description: "Please share what the playground needs."
    }}
  end

  def new_topic_mail(to:)
    have_enqueued_mail(NotificationServiceMailer, :new_topic).with(to.id, anything, anything)
  end

  def projekt_manager_of(projekt, *permissions, switch: true)
    user = create(:user, adm_email_on_new_topic: switch)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    user
  end

  describe "a citizen opens a topic in the community of a proposal" do
    before { login_as(citizen) }

    it "mails the administrators who switched on emails for new topics" do
      expect { open_topic }.to have_enqueued_mail(NotificationServiceMailer, :new_topic)
        .with(notified_admin.id, community.id, kind_of(Integer))

      expect(Topic.last).to have_attributes(community: community, author: citizen)
      expect(response).to redirect_to(community_path(community))
    end

    it "does not mail administrators who left the switch off" do
      expect { open_topic }.not_to new_topic_mail(to: silent_admin)

      expect(Topic.last.community).to eq community
    end

    it "mails the projekt managers of the proposal's projekt who may get notifications and switched it on" do
      manager = projekt_manager_of(projekt, :get_notifications)

      expect { open_topic }.to new_topic_mail(to: manager)
    end

    it "does not mail projekt managers without the permission to get notifications" do
      manager = projekt_manager_of(projekt, :manage)

      expect { open_topic }.not_to new_topic_mail(to: manager)
      expect(Topic.last.community).to eq community
    end

    it "does not mail projekt managers who left the switch off" do
      manager = projekt_manager_of(projekt, :get_notifications, switch: false)

      expect { open_topic }.not_to new_topic_mail(to: manager)
    end

    it "does not mail projekt managers of other projekts" do
      manager = projekt_manager_of(create(:projekt), :get_notifications)

      expect { open_topic }.not_to new_topic_mail(to: manager)
    end

    it "does not mail moderators, who have no such switch" do
      moderator = create(:moderator, user: create(:user, adm_email_on_new_topic: true)).user

      expect { open_topic }.not_to new_topic_mail(to: moderator)
    end

    # pins today's behaviour: only an assignment to the projekt counts, "manage all projekts" does not
    it "does not mail projekt managers who manage all projekts without an assignment" do
      user = create(:user, adm_email_on_new_topic: true)
      create(:projekt_manager, :manage_all, user: user)

      expect { open_topic }.not_to new_topic_mail(to: user)
    end

    # pins today's behaviour: unlike the other staff emails, unconfirmed accounts are not left out
    it "mails administrators whose account is not confirmed" do
      notified_admin.update_column(:confirmed_at, nil)

      expect { open_topic }.to new_topic_mail(to: notified_admin)
    end

    # pins today's behaviour: the community page is switched off, but topics can still be posted
    it "mails the administrators although the community feature is switched off" do
      set_setting("feature.community", nil)

      expect { open_topic }.to new_topic_mail(to: notified_admin)
      expect(Topic.last.community).to eq community
    end

    it "sends again for every topic" do
      expect { 2.times { open_topic } }.to new_topic_mail(to: notified_admin).exactly(2).times
    end
  end

  # pins today's behaviour: the person who opens the topic is not left out
  it "mails an administrator about the topic he opened himself" do
    login_as(notified_admin)

    expect { open_topic }.to new_topic_mail(to: notified_admin)
    expect(Topic.last.author).to eq notified_admin
  end

  describe "a topic in the community of a budget proposal" do
    let(:investment) { create(:budget_investment) }

    before { login_as(citizen) }

    it "mails the administrators who switched on emails for new topics" do
      expect { open_topic(in_community: investment.community) }.to new_topic_mail(to: notified_admin)

      expect(Topic.last.community).to eq investment.community
    end

    # pins today's behaviour: only the proposal's projekt is looked up, so no projekt manager gets it here
    it "does not mail the projekt managers of the budget's projekt" do
      manager = projekt_manager_of(investment.budget.projekt_phase.projekt, :get_notifications)

      expect { open_topic(in_community: investment.community) }.not_to new_topic_mail(to: manager)
      expect(Topic.last.community).to eq investment.community
    end
  end

  describe "no topic is saved" do
    it "mails nobody when the topic has no title" do
      login_as(citizen)

      expect { open_topic(title: "") }.not_to have_enqueued_mail(NotificationServiceMailer, :new_topic)
      expect(response).to have_http_status(:ok)
      expect(Topic.count).to eq 0
    end

    it "mails nobody when nobody is logged in" do
      expect { open_topic }.not_to have_enqueued_mail(NotificationServiceMailer, :new_topic)
      expect(response).to redirect_to(root_path)
      expect(Topic.count).to eq 0
    end
  end
end
