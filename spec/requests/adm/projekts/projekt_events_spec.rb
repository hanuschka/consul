require "rails_helper"

describe "Adm projekt events: notifications", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_event_phase, projekt: projekt) }
  let!(:event) { create(:projekt_event, projekt_phase: phase) }
  let(:subscriber) { create(:user) }
  let(:events_path) { projekt_events_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  def send_notifications
    post send_notifications_adm_projekts_phase_projekt_event_path(phase, event)
  end

  def sign_in_manager(*permissions, on: projekt)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
    login_as(manager.user)
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "notifies the subscribers of the projekt and returns to the event list" do
      expect { send_notifications }
        .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event).with(subscriber.id, event.id)

      expect(response).to redirect_to(events_path)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_events.send_notifications.success")
      expect(Notification.where(user: subscriber, notifiable: event)).to exist
    end

    it "notifies the subscribers again when it is triggered a second time" do
      # pins today's behaviour: there is no guard against sending the same event twice
      expect { 2.times { send_notifications } }
        .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event)
        .with(subscriber.id, event.id).twice
    end

    it "does not notify users who do not follow the projekt" do
      outsider = create(:user)

      expect { send_notifications }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event).with(outsider.id, event.id)
    end

    it "sends nothing when the event is only changed" do
      expect do
        patch adm_projekts_phase_projekt_event_path(phase, event),
              params: { projekt_event: { title: "New title" }}
      end.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event)
    end
  end

  context "as a projekt manager with 'manage' on the projekt" do
    before { sign_in_manager(:manage) }

    it "notifies the subscribers" do
      expect { send_notifications }
        .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event).with(subscriber.id, event.id)
    end
  end

  context "as a projekt manager with 'manage' on another projekt" do
    before { sign_in_manager(:manage, on: create(:projekt)) }

    it "sends nothing" do
      expect { send_notifications }.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event)
    end
  end

  context "as a plain user" do
    before { login_as(create(:user)) }

    it "sends nothing" do
      expect { send_notifications }.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_event)
    end
  end
end
