require "rails_helper"

describe "Sending phase notifications through the internal API", type: :request do
  include ActiveJob::TestHelper

  let(:internal_client) { InternalApiClient.create!(name: "demokratie.today") }
  let(:headers) { { "Authorization" => "Bearer #{internal_client.auth_token}" } }
  let(:projekt) { create(:projekt) }
  let(:question_phase) { create(:notification_question_phase, projekt: projekt) }
  let(:argument_phase) { create(:notification_argument_phase, projekt: projekt) }
  let(:subscriber) { create(:user) }

  before do
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
    create(:adm_projekt_question, projekt_phase: question_phase)
    create(:adm_projekt_argument, projekt_phase: argument_phase)
  end

  def send_notifications(phase, resource_type, request_headers: headers)
    post send_notifications_internal_api_projekt_phase_path(phase),
         params: { resource_type: resource_type }, headers: request_headers
  end

  # pins today's behaviour: any internal API client may send, the action checks no further permission
  it "notifies the subscribers about the questions of the phase" do
    expect { send_notifications(question_phase, "projekt_questions") }
      .to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)
      .with(subscriber.id, question_phase.id)

    expect(response).to have_http_status(:no_content)
  end

  it "notifies the subscribers about the arguments of the phase" do
    expect { send_notifications(argument_phase, "projekt_arguments") }
      .to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)
      .with(subscriber.id, argument_phase.id)

    expect(response).to have_http_status(:no_content)
  end

  it "sends nothing while the phase has no questions" do
    question_phase.questions.destroy_all

    expect { send_notifications(question_phase, "projekt_questions") }
      .not_to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)
  end

  it "sends nothing for any other kind of content" do
    expect { send_notifications(question_phase, "projekt_events") }
      .not_to have_enqueued_mail(NotificationServiceMailer)
  end

  it "sends nothing without a valid token" do
    expect do
      expect { send_notifications(question_phase, "projekt_questions", request_headers: {}) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end.not_to have_enqueued_mail(NotificationServiceMailer)
  end
end
