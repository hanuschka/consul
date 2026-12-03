require "rails_helper"

describe "Email with the export of a poll question by street", type: :request do
  include ActiveJob::TestHelper

  let(:phase) { create(:voting_phase) }
  let(:question) { create(:poll_question, poll: phase.poll, title: "Wo fehlt ein Zebrastreifen?") }
  let(:file_name) { "poll_question_#{question.id}_answers_streets_2026-03-04-09-30.csv" }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  after { FileUtils.rm_f(Rails.root.join("tmp", file_name)) }

  def export
    perform_enqueued_jobs(only: CsvJobs::PollQuestionAnswersStreetsExporterJob) do
      get polls_question_csv_answers_streets_path(question.id, format: :csv)
    end
  end

  # pins today's behaviour: the browser gets an empty answer, the file only comes by email
  it "mails the administrator who asked for it the file" do
    admin = create(:administrator).user
    login_as(admin)

    expect { export }
      .to have_enqueued_mail(Mailer, :file_ready).with(admin, file_name, "tmp/#{file_name}").once

    expect(response).to have_http_status(:no_content)
    expect(File.read(Rails.root.join("tmp", file_name))).to start_with %("Wo fehlt ein Zebrastreifen?")
  end

  it "mails a projekt manager who may manage the poll's projekt the file" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: phase.projekt, projekt_manager: manager,
                                        permissions: ["manage"])
    login_as(manager.user)

    expect { export }
      .to have_enqueued_mail(Mailer, :file_ready).with(manager.user, file_name, "tmp/#{file_name}")
  end

  it "neither exports nor mails for a projekt manager who may only moderate the projekt" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: phase.projekt, projekt_manager: manager,
                                        permissions: ["moderate"])
    login_as(manager.user)

    expect do
      expect { get polls_question_csv_answers_streets_path(question.id, format: :csv) }
        .to raise_error(ActionController::UnknownFormat)
    end.not_to have_enqueued_job(CsvJobs::PollQuestionAnswersStreetsExporterJob)

    expect(enqueued_jobs).to be_empty
  end

  it "neither exports nor mails for a citizen" do
    login_as(create(:user))

    expect do
      expect { get polls_question_csv_answers_streets_path(question.id, format: :csv) }
        .to raise_error(ActionController::UnknownFormat)
    end.not_to have_enqueued_job(CsvJobs::PollQuestionAnswersStreetsExporterJob)

    expect(enqueued_jobs).to be_empty
  end
end
