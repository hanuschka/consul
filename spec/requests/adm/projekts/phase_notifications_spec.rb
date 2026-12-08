require "rails_helper"

# The phase's own send_notifications action, next to the buttons in the lists of questions and arguments.
describe "Adm projekt phase: send notifications", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:question_phase) { create(:notification_question_phase, projekt: projekt) }
  let(:argument_phase) { create(:notification_argument_phase, projekt: projekt) }
  let(:subscriber) { create(:user) }

  before do
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
    create(:adm_projekt_question, projekt_phase: question_phase)
    create(:adm_projekt_argument, projekt_phase: argument_phase)
  end

  def send_notifications(phase, resource_type)
    post send_notifications_adm_projekts_phase_path(phase), params: { resource_type: resource_type }
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "notifies the subscribers about the questions of the phase" do
      expect { send_notifications(question_phase, "projekt_questions") }
        .to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)
        .with(subscriber.id, question_phase.id)

      expect(response).to have_http_status(:ok)
    end

    it "notifies the subscribers about the arguments of the phase" do
      expect { send_notifications(argument_phase, "projekt_arguments") }
        .to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)
        .with(subscriber.id, argument_phase.id)

      expect(response).to have_http_status(:ok)
    end

    it "sends nothing while the phase has no questions" do
      question_phase.questions.destroy_all

      expect { send_notifications(question_phase, "projekt_questions") }
        .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)
    end

    it "sends nothing while the phase has no arguments" do
      argument_phase.projekt_arguments.destroy_all

      expect { send_notifications(argument_phase, "projekt_arguments") }
        .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)
    end

    it "sends nothing for any other kind of content" do
      expect { send_notifications(question_phase, "projekt_events") }
        .not_to have_enqueued_mail(NotificationServiceMailer)

      expect(response).to have_http_status(:ok)
    end
  end

  context "as a plain user" do
    before { login_as(create(:user)) }

    it "sends nothing" do
      expect do
        send_notifications(question_phase, "projekt_questions")
        send_notifications(argument_phase, "projekt_arguments")
      end.not_to have_enqueued_mail(NotificationServiceMailer)
    end
  end
end
