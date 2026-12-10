require "rails_helper"

# The export is prepared in the background and mailed as an attachment (file_ready).
describe "Email with the export of a poll question by street", type: :request do
  include ActiveJob::TestHelper

  let(:phase) { create(:voting_phase) }
  let(:question) { create(:poll_question, poll: phase.poll, title: "Wo fehlt ein Zebrastreifen?") }
  let(:file_name) { "poll_question_#{question.id}_answers_streets_2026-03-04-09-30.csv" }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  before { ActionMailer::Base.deliveries.clear }

  def export
    perform_enqueued_jobs(only: CsvJobs::PollQuestionAnswersStreetsExporterJob) do
      get polls_question_csv_answers_streets_path(question.id, format: :csv)
    end
  end

  def mailed_csv(to:)
    mails = ActionMailer::Base.deliveries.select { |mail| mail.to == [to.email] }
    expect(mails.size).to eq 1
    expect(mails.first.attachments.first.filename).to eq file_name
    mails.first.attachments.first.body.decoded.force_encoding("UTF-8")
  end

  # pins today's behaviour: the browser gets an empty answer, the file only comes by email
  it "mails the administrator who asked for it the file" do
    admin = create(:administrator).user
    login_as(admin)

    export

    expect(response).to have_http_status(:no_content)
    expect(mailed_csv(to: admin)).to start_with %("Wo fehlt ein Zebrastreifen?")
  end

  it "mails a projekt manager who may manage the poll's projekt the file" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: phase.projekt, projekt_manager: manager,
                                        permissions: ["manage"])
    login_as(manager.user)

    export

    expect(mailed_csv(to: manager.user)).to start_with %("Wo fehlt ein Zebrastreifen?")
  end

  it "neither exports nor mails for a projekt manager who may only moderate the projekt" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: phase.projekt, projekt_manager: manager,
                                        permissions: ["moderate"])
    login_as(manager.user)

    expect do
      get polls_question_csv_answers_streets_path(question.id, format: :csv)
    end.not_to have_enqueued_job(CsvJobs::PollQuestionAnswersStreetsExporterJob)

    expect(response).to have_http_status(:forbidden)
    expect(enqueued_jobs).to be_empty
  end

  it "neither exports nor mails for a citizen" do
    login_as(create(:user))

    expect do
      get polls_question_csv_answers_streets_path(question.id, format: :csv)
    end.not_to have_enqueued_job(CsvJobs::PollQuestionAnswersStreetsExporterJob)

    expect(response).to have_http_status(:forbidden)
    expect(enqueued_jobs).to be_empty
  end
end
