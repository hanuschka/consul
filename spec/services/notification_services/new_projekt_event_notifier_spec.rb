require "rails_helper"

describe NotificationServices::NewProjektEventNotifier do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:projekt_event) do
    create(:projekt_event, projekt_phase: create(:notification_event_phase, projekt: projekt))
  end
  let(:resource) { projekt_event }
  let(:mail_action) { :new_projekt_event }

  def notify
    described_class.call(projekt_event.id)
  end

  it_behaves_like "a notifier of the projekt's subscribers"

  it "mails nobody when the event has no projekt phase" do
    ProjektSubscription.follow!(user: create(:user), projekt: projekt)
    projekt_event.update_column(:projekt_phase_id, nil)

    expect { notify }.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event)
  end
end
