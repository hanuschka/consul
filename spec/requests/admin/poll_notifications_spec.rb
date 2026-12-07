require "rails_helper"

# The button exists only in the old backend, /adm has no way to send this email.
describe "Admin poll notifications", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:poll) { create(:poll, projekt_phase: create(:voting_phase, projekt: projekt)) }
  let(:subscriber) { create(:user) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.polls"] = true
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  def send_notifications
    post send_notifications_admin_poll_path(poll)
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "notifies the subscribers of the poll's projekt and returns to the poll" do
      expect { send_notifications }
        .to have_enqueued_mail(NotificationServiceMailer, :new_poll).with(subscriber.id, poll.id)

      expect(response).to redirect_to(admin_poll_path(poll))
      expect(flash[:notice]).to eq I18n.t("custom.admin.polls.poll.notifications_sent")
      expect(Notification.where(user: subscriber, notifiable: poll)).to exist
    end

    it "notifies the subscribers again when it is triggered a second time" do
      # pins today's behaviour: there is no guard against sending the same poll twice
      expect { 2.times { send_notifications } }
        .to have_enqueued_mail(NotificationServiceMailer, :new_poll).with(subscriber.id, poll.id).twice
    end

    it "does not notify users who do not follow the projekt" do
      outsider = create(:user)

      expect { send_notifications }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_poll).with(outsider.id, poll.id)
    end
  end

  context "as a plain user" do
    before { login_as(create(:user)) }

    it "sends nothing" do
      expect { send_notifications }.not_to have_enqueued_mail(NotificationServiceMailer, :new_poll)
    end
  end
end
