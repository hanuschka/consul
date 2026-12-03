require "rails_helper"

describe CsvJobs::PollQuestionAnswersStreetsExporterJob do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:question) { create(:poll_question, title: "Wo fehlt ein Zebrastreifen?") }
  let(:file_name) { "poll_question_#{question.id}_answers_streets_2026-03-04-09-30.csv" }
  let(:file) { Rails.root.join("tmp", file_name) }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  before do
    create(:poll_question_answer, question: question, title: "Ja", given_order: 1)
    create(:poll_question_answer, question: question, title: "Nein", given_order: 2)
    create(:registered_address, street_name: "Hauptstraße")
  end

  after { FileUtils.rm_f(file) }

  it "writes the question title and the answer titles as header and one row per street" do
    described_class.perform_now(admin.id, question.id)

    lines = File.read(file).lines.map(&:chomp)
    expect(lines.first).to eq %("Wo fehlt ein Zebrastreifen?";"Ja";"Nein")
    expect(lines).to include %("Hauptstraße";"0";"0")
  end

  it "mails the exporting user the file" do
    expect { described_class.perform_now(admin.id, question.id) }
      .to have_enqueued_mail(Mailer, :file_ready)
      .with(admin, file_name, "tmp/#{file_name}")
  end

  it "fails for an unknown question without writing a file" do
    expect { described_class.perform_now(admin.id, 0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(Dir.glob(Rails.root.join("tmp", "poll_question_0_answers_streets_*"))).to be_empty
  end

  it "fails for an unknown exporting user" do
    expect { described_class.perform_now(0, question.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
