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
end
