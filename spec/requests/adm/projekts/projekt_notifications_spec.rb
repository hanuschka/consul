require "rails_helper"

describe "Adm projekt notifications", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_projekt_notification_phase, projekt: projekt) }
  let(:subscriber) { create(:user) }
  let(:notifications_path) { projekt_notifications_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      def create_notification(attributes = { title: "Road closed", body: "From Monday on." })
        post adm_projekts_phase_projekt_notifications_path(phase), params: { projekt_notification: attributes }
      end

      it "creates the notification and returns to the notification list" do
        expect { create_notification }.to change { phase.projekt_notifications.count }.by(1)

        expect(response).to redirect_to(notifications_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_notifications.create.success")
        expect(phase.projekt_notifications.last).to have_attributes(title: "Road closed", body: "From Monday on.")
      end

      it "sends the notification to the subscribers of the projekt without a further click" do
        expect { create_notification }
          .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_notification)
          .with(subscriber.id, anything)

        expect(Notification.where(user: subscriber, notifiable: phase.projekt_notifications.last)).to exist
      end

      it "does not send anything to users who did not follow the projekt" do
        outsider = create(:user)

        expect { create_notification }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_notification)
          .with(outsider.id, anything)
      end

      it "creates and sends a notification with a blank title and body" do
        # pins today's behaviour: the model has no validation, so the form never renders an error
        expect { create_notification(title: "", body: "") }
          .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_notification)

        expect(phase.projekt_notifications.count).to eq 1
      end

      it "raises on a phase that is not a notification phase" do
        # pins today's behaviour: only the notification phase has projekt_notifications
        other_phase = create(:proposal_phase, projekt: projekt)

        expect do
          post adm_projekts_phase_projekt_notifications_path(other_phase),
               params: { projekt_notification: { title: "Road closed", body: "From Monday on." }}
        end.to raise_error(NoMethodError)
      end
    end

    describe "PATCH update" do
      let!(:notification) { create(:notification_projekt_notification, projekt_phase: phase, title: "Old title") }

      def update_notification
        patch adm_projekts_phase_projekt_notification_path(phase, notification),
              params: { projekt_notification: { title: "New title" }}
      end

      it "saves the change and returns to the notification list" do
        update_notification

        expect(response).to redirect_to(notifications_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_notifications.update.success")
        expect(notification.reload.title).to eq "New title"
      end

      it "sends nothing" do
        expect { update_notification }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_notification)
      end
    end

    describe "DELETE destroy" do
      let!(:notification) { create(:notification_projekt_notification, projekt_phase: phase) }

      def destroy_notification
        delete adm_projekts_phase_projekt_notification_path(phase, notification)
      end

      it "removes the notification and returns to the notification list" do
        expect { destroy_notification }.to change { phase.projekt_notifications.count }.by(-1)

        expect(response).to redirect_to(notifications_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_notifications.destroy.success")
      end

      it "sends nothing" do
        expect { destroy_notification }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_notification)
      end
    end
  end

  describe "access" do
    let!(:notification) { create(:notification_projekt_notification, projekt_phase: phase, title: "Old title") }

    def sign_in_manager(*permissions, on: projekt)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
      login_as(manager.user)
    end

    def attempt_writes
      [
        [:post, adm_projekts_phase_projekt_notifications_path(phase),
         { projekt_notification: { title: "New", body: "Text" }}],
        [:patch, adm_projekts_phase_projekt_notification_path(phase, notification),
         { projekt_notification: { title: "Changed" }}],
        [:delete, adm_projekts_phase_projekt_notification_path(phase, notification), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "allowed to write projekt notifications" do
      it "creates, updates and deletes notifications" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    shared_examples "refused to write projekt notifications" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [ProjektNotification.count, notification.reload.title] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end

      it "sends nothing" do
        expect { attempt_writes }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_notification)
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it_behaves_like "allowed to write projekt notifications"
    end

    context "as a projekt manager with 'manage' on the projekt" do
      before { sign_in_manager(:manage) }

      it_behaves_like "allowed to write projekt notifications"
    end

    context "as a projekt manager with only 'moderate' on the projekt" do
      before { sign_in_manager(:moderate) }

      it_behaves_like "refused to write projekt notifications"
    end

    context "as a projekt manager with 'manage' on another projekt" do
      before { sign_in_manager(:manage, on: create(:projekt)) }

      it_behaves_like "refused to write projekt notifications"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write projekt notifications"
    end
  end
end
