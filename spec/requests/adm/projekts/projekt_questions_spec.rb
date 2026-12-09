require "rails_helper"

describe "Adm projekt questions", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_question_phase, projekt: projekt) }
  let(:livestream_phase) { create(:notification_livestream_phase, projekt: projekt) }
  let(:livestream) do
    allow_any_instance_of(ProjektLivestream).to receive(:fetch_video_details)
    create(:notification_livestream, projekt_phase: livestream_phase)
  end
  let(:subscriber) { create(:user) }
  let(:questions_path) { projekt_questions_adm_projekts_phase_path(phase) }
  let(:livestream_path) { adm_projekts_phase_projekt_livestream_path(livestream_phase, livestream) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      def create_question(attributes, target_phase = phase)
        post adm_projekts_phase_projekt_questions_path(target_phase), params: { projekt_question: attributes }
      end

      it "creates the question with the signed-in user as author and returns to the question list" do
        expect { create_question(title: "Is the plan good?") }.to change { phase.questions.count }.by(1)

        expect(response).to redirect_to(questions_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_questions.create.success")
        expect(phase.questions.last).to have_attributes(title: "Is the plan good?", author: admin)
      end

      it "saves the answer options" do
        create_question(title: "Is the plan good?",
                        question_options_attributes: { "0" => { value: "Yes" }, "1" => { value: "No" }})

        expect(phase.questions.last.question_options.map(&:value)).to eq %w[Yes No]
      end

      it "returns to the livestream page when the question belongs to a livestream" do
        expect { create_question({ title: "Ready?", projekt_livestream_id: livestream.id }, livestream_phase) }
          .to change { livestream.projekt_questions.count }.by(1)

        expect(response).to redirect_to(livestream_path)
      end

      it "renders the form again without a title" do
        expect { create_question(title: "") }.not_to change(ProjektQuestion, :count)

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    describe "PATCH update" do
      let!(:question) { create(:adm_projekt_question, projekt_phase: phase, title: "Old title") }

      def update_question(attributes, record = question, target_phase = phase)
        patch adm_projekts_phase_projekt_question_path(target_phase, record),
              params: { projekt_question: attributes }
      end

      it "saves the change and returns to the question list" do
        update_question(title: "New title")

        expect(response).to redirect_to(questions_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_questions.update.success")
        expect(question.reload.title).to eq "New title"
      end

      it "returns to the livestream page for a livestream question" do
        livestream_question = create(:adm_projekt_question, projekt_phase: livestream_phase,
                                                            projekt_livestream: livestream)

        update_question({ title: "New title" }, livestream_question, livestream_phase)

        expect(response).to redirect_to(livestream_path)
        expect(livestream_question.reload.title).to eq "New title"
      end

      it "renders the form again with an empty title and keeps the question" do
        update_question(title: "")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(question.reload.title).to eq "Old title"
      end
    end

    describe "DELETE destroy" do
      let!(:question) { create(:adm_projekt_question, projekt_phase: phase) }

      it "removes the question and returns to the question list" do
        expect { delete adm_projekts_phase_projekt_question_path(phase, question) }
          .to change { phase.questions.count }.by(-1)

        expect(response).to redirect_to(questions_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_questions.destroy.success")
      end

      it "returns to the livestream page for a livestream question" do
        livestream_question = create(:adm_projekt_question, projekt_phase: livestream_phase,
                                                            projekt_livestream: livestream)

        delete adm_projekts_phase_projekt_question_path(livestream_phase, livestream_question)

        expect(response).to redirect_to(livestream_path)
        expect(ProjektQuestion.where(id: livestream_question.id)).not_to exist
      end
    end

    describe "POST send_notifications" do
      def send_notifications
        post send_notifications_adm_projekts_phase_projekt_questions_path(phase)
      end

      it "notifies the subscribers when the phase has questions and returns to the question list" do
        create(:adm_projekt_question, projekt_phase: phase)

        expect { send_notifications }
          .to have_enqueued_mail(NotificationServiceMailer, :projekt_questions).with(subscriber.id, phase.id)

        expect(response).to redirect_to(questions_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_questions.send_notifications.success")
        expect(Notification.where(user: subscriber, notifiable: phase)).to exist
      end

      it "sends nothing while the phase has no questions" do
        expect { send_notifications }
          .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)

        expect(response).to redirect_to(questions_path)
      end
    end
  end

  describe "access" do
    let!(:question) { create(:adm_projekt_question, projekt_phase: phase, title: "Old title") }

    def sign_in_manager(*permissions, on: projekt)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
      login_as(manager.user)
    end

    def attempt_writes
      [
        [:post, adm_projekts_phase_projekt_questions_path(phase), { projekt_question: { title: "New question" }}],
        [:patch, adm_projekts_phase_projekt_question_path(phase, question),
         { projekt_question: { title: "Changed" }}],
        [:post, send_notifications_adm_projekts_phase_projekt_questions_path(phase), {}],
        [:delete, adm_projekts_phase_projekt_question_path(phase, question), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "allowed to write questions" do
      it "creates, updates, notifies about and deletes questions" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    shared_examples "refused to write questions" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [ProjektQuestion.count, question.reload.title] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end

      it "sends nothing" do
        expect { attempt_writes }
          .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it_behaves_like "allowed to write questions"
    end

    context "as a projekt manager with 'manage' on the projekt" do
      before { sign_in_manager(:manage) }

      it_behaves_like "allowed to write questions"
    end

    context "as a projekt manager with only 'moderate' on the projekt" do
      before { sign_in_manager(:moderate) }

      it_behaves_like "refused to write questions"
    end

    context "as a projekt manager with 'manage' on another projekt" do
      before { sign_in_manager(:manage, on: create(:projekt)) }

      it_behaves_like "refused to write questions"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write questions"
    end
  end
end
