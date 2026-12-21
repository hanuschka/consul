require "rails_helper"

describe NotificationServices::NewProjektNotificationNotifier do
  let(:projekt) { create(:projekt) }
  let(:projekt_notification) do
    create(:notification_projekt_notification,
           projekt_phase: create(:notification_projekt_notification_phase, projekt: projekt))
  end
  let(:resource) { projekt_notification }
  let(:mail_action) { :new_projekt_notification }

  def notify
    described_class.call(projekt_notification.id)
  end

  it_behaves_like "a notifier of the projekt's subscribers"

  describe "a phase added after following" do
    include_context "with notification recipient tracking"

    it "mails those who followed on the website and those who followed through WhatsApp" do
      website_follower = create(:user)
      whatsapp_follower = create(:user)
      ProjektSubscription.follow!(user: website_follower, projekt: projekt)
      Whatsapp::Subscriptions.follow(user: whatsapp_follower, projekt: projekt)

      later_phase = create(:notification_projekt_notification_phase, projekt: projekt)
      later_notification = create(:notification_projekt_notification, projekt_phase: later_phase)

      recipient_ids = recipient_ids_of(mail_action) { described_class.call(later_notification.id) }

      expect(recipient_ids).to contain_exactly(website_follower.id, whatsapp_follower.id)
    end
  end
end
