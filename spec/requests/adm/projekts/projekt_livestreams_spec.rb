require "rails_helper"

describe "Adm projekt livestreams", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_livestream_phase, projekt: projekt) }
  let(:subscriber) { create(:user) }
  let(:livestreams_path) { projekt_livestreams_adm_projekts_phase_path(phase) }
  let(:valid_attributes) do
    { url: "https://example.org/stream", title: "Town hall", starts_at: 1.day.from_now.iso8601 }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow_any_instance_of(ProjektLivestream).to receive(:fetch_video_details)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      def create_livestream(attributes = valid_attributes)
        post adm_projekts_phase_projekt_livestreams_path(phase), params: { projekt_livestream: attributes }
      end

      it "creates the livestream and returns to the livestream list" do
        expect { create_livestream }.to change { phase.projekt_livestreams.count }.by(1)

        expect(response).to redirect_to(livestreams_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_livestreams.create.success")
        expect(phase.projekt_livestreams.last).to have_attributes(url: "https://example.org/stream", title: "Town hall")
      end

      it "does not notify the subscribers by itself" do
        expect { create_livestream }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_livestream)
      end

      it "renders the form again without a url" do
        expect { create_livestream(valid_attributes.merge(url: "")) }
          .not_to change(ProjektLivestream, :count)

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    describe "PATCH update" do
      let!(:livestream) { create(:notification_livestream, projekt_phase: phase, title: "Old title") }

      it "saves the change and returns to the livestream list" do
        patch adm_projekts_phase_projekt_livestream_path(phase, livestream),
              params: { projekt_livestream: { title: "New title" }}

        expect(response).to redirect_to(livestreams_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_livestreams.update.success")
        expect(livestream.reload.title).to eq "New title"
      end

      it "renders the form again with an empty url and keeps the livestream" do
        patch adm_projekts_phase_projekt_livestream_path(phase, livestream),
              params: { projekt_livestream: { url: "" }}

        expect(response).to have_http_status(:unprocessable_entity)
        expect(livestream.reload.url).to eq "https://example.org/stream"
      end
    end

    describe "DELETE destroy" do
      let!(:livestream) { create(:notification_livestream, projekt_phase: phase) }

      it "removes the livestream and returns to the livestream list" do
        expect { delete adm_projekts_phase_projekt_livestream_path(phase, livestream) }
          .to change { phase.projekt_livestreams.count }.by(-1)

        expect(response).to redirect_to(livestreams_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_livestreams.destroy.success")
      end

      it "removes the questions of the livestream and keeps the other questions of the phase" do
        livestream_question = create(:adm_projekt_question, projekt_phase: phase, projekt_livestream: livestream)
        other_livestream = create(:notification_livestream, projekt_phase: phase)
        other_question = create(:adm_projekt_question, projekt_phase: phase, projekt_livestream: other_livestream)

        delete adm_projekts_phase_projekt_livestream_path(phase, livestream)

        expect(ProjektQuestion.where(id: livestream_question.id)).not_to exist
        expect(ProjektQuestion.where(id: other_question.id)).to exist
      end
    end

    describe "POST send_notifications" do
      let!(:livestream) { create(:notification_livestream, projekt_phase: phase) }

      def send_notifications
        post send_notifications_adm_projekts_phase_projekt_livestream_path(phase, livestream)
      end

      it "notifies the subscribers of the projekt and returns to the livestream list" do
        expect { send_notifications }
          .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_livestream)
          .with(subscriber.id, livestream.id)

        expect(response).to redirect_to(livestreams_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_livestreams.send_notifications.success")
        expect(Notification.where(user: subscriber, notifiable: livestream)).to exist
      end

      it "notifies the subscribers again when it is triggered a second time" do
        # pins today's behaviour: there is no guard against sending the same livestream twice
        expect { 2.times { send_notifications } }
          .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_livestream)
          .with(subscriber.id, livestream.id).twice
      end
    end
  end

  describe "access" do
    let!(:livestream) { create(:notification_livestream, projekt_phase: phase, title: "Old title") }

    def sign_in_manager(*permissions, on: projekt)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
      login_as(manager.user)
    end

    def attempt_writes
      [
        [:post, adm_projekts_phase_projekt_livestreams_path(phase), { projekt_livestream: valid_attributes }],
        [:patch, adm_projekts_phase_projekt_livestream_path(phase, livestream),
         { projekt_livestream: { title: "Changed" }}],
        [:post, send_notifications_adm_projekts_phase_projekt_livestream_path(phase, livestream), {}],
        [:delete, adm_projekts_phase_projekt_livestream_path(phase, livestream), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "allowed to write livestreams" do
      it "creates, updates, notifies about and deletes livestreams" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    shared_examples "refused to write livestreams" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [ProjektLivestream.count, livestream.reload.title] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end

      it "sends nothing" do
        expect { attempt_writes }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_livestream)
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it_behaves_like "allowed to write livestreams"
    end

    context "as a projekt manager with 'manage' on the projekt" do
      before { sign_in_manager(:manage) }

      it_behaves_like "allowed to write livestreams"
    end

    context "as a projekt manager with only 'moderate' on the projekt" do
      before { sign_in_manager(:moderate) }

      it_behaves_like "refused to write livestreams"
    end

    context "as a projekt manager with 'manage' on another projekt" do
      before { sign_in_manager(:manage, on: create(:projekt)) }

      it_behaves_like "refused to write livestreams"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write livestreams"
    end
  end
end
