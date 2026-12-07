require "rails_helper"

describe "Adm projekt arguments", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_argument_phase, projekt: projekt) }
  let(:subscriber) { create(:user) }
  let(:arguments_path) { projekt_arguments_adm_projekts_phase_path(phase) }
  let(:valid_attributes) do
    { name: "Maria Schmidt", party: "Green Party", pro: "1",
      position: "Bike paths strengthen mobility", note: "More people would cycle to work." }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      def create_argument(attributes = valid_attributes)
        post adm_projekts_phase_projekt_arguments_path(phase), params: { projekt_argument: attributes }
      end

      it "creates the argument and returns to the argument list" do
        expect { create_argument }.to change { phase.projekt_arguments.count }.by(1)

        expect(response).to redirect_to(arguments_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_arguments.create.success")
        expect(phase.projekt_arguments.last).to have_attributes(
          name: "Maria Schmidt", party: "Green Party", pro: true,
          position: "Bike paths strengthen mobility", note: "More people would cycle to work."
        )
      end

      it "stores a contra argument" do
        create_argument(valid_attributes.merge(pro: "0"))

        expect(phase.projekt_arguments.last.pro).to be false
      end

      it "does not notify the subscribers by itself" do
        expect { create_argument }
          .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)
      end

      %i[name position note].each do |field|
        it "renders the form again without #{field}" do
          expect { create_argument(valid_attributes.merge(field => "")) }
            .not_to change(ProjektArgument, :count)

          expect(response).to have_http_status(:unprocessable_entity)
        end
      end
    end

    describe "PATCH update" do
      let!(:argument) { create(:adm_projekt_argument, projekt_phase: phase, name: "Old name") }

      def update_argument(attributes)
        patch adm_projekts_phase_projekt_argument_path(phase, argument), params: { projekt_argument: attributes }
      end

      it "saves the change and returns to the argument list" do
        update_argument(name: "New name", note: "New rationale")

        expect(response).to redirect_to(arguments_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_arguments.update.success")
        expect(argument.reload).to have_attributes(name: "New name", note: "New rationale")
      end

      it "renders the form again with an empty name and keeps the argument" do
        update_argument(name: "")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(argument.reload.name).to eq "Old name"
      end
    end

    describe "DELETE destroy" do
      let!(:argument) { create(:adm_projekt_argument, projekt_phase: phase) }

      it "removes the argument and returns to the argument list" do
        expect { delete adm_projekts_phase_projekt_argument_path(phase, argument) }
          .to change { phase.projekt_arguments.count }.by(-1)

        expect(response).to redirect_to(arguments_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_arguments.destroy.success")
      end
    end

    describe "POST send_notifications" do
      def send_notifications
        post send_notifications_adm_projekts_phase_projekt_arguments_path(phase)
      end

      it "notifies the subscribers when the phase has arguments and returns to the argument list" do
        create(:adm_projekt_argument, projekt_phase: phase)

        expect { send_notifications }
          .to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments).with(subscriber.id, phase.id)

        expect(response).to redirect_to(arguments_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_arguments.send_notifications.success")
        expect(Notification.where(user: subscriber, notifiable: phase)).to exist
      end

      it "sends nothing while the phase has no arguments" do
        expect { send_notifications }
          .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)

        expect(response).to redirect_to(arguments_path)
      end
    end
  end

  describe "access" do
    let!(:argument) { create(:adm_projekt_argument, projekt_phase: phase, name: "Old name") }

    def sign_in_manager(*permissions, on: projekt)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
      login_as(manager.user)
    end

    def attempt_writes
      [
        [:post, adm_projekts_phase_projekt_arguments_path(phase), { projekt_argument: valid_attributes }],
        [:patch, adm_projekts_phase_projekt_argument_path(phase, argument),
         { projekt_argument: { name: "Changed" }}],
        [:post, send_notifications_adm_projekts_phase_projekt_arguments_path(phase), {}],
        [:delete, adm_projekts_phase_projekt_argument_path(phase, argument), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "allowed to write arguments" do
      it "creates, updates, notifies about and deletes arguments" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    shared_examples "refused to write arguments" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [ProjektArgument.count, argument.reload.name] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end

      it "sends nothing" do
        expect { attempt_writes }
          .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it_behaves_like "allowed to write arguments"
    end

    context "as a projekt manager with 'manage' on the projekt" do
      before { sign_in_manager(:manage) }

      it_behaves_like "allowed to write arguments"
    end

    context "as a projekt manager with only 'moderate' on the projekt" do
      before { sign_in_manager(:moderate) }

      it_behaves_like "refused to write arguments"
    end

    context "as a projekt manager with 'manage' on another projekt" do
      before { sign_in_manager(:manage, on: create(:projekt)) }

      it_behaves_like "refused to write arguments"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write arguments"
    end
  end
end
