require "rails_helper"

describe CsvJobs::PollQuestionAnswersStreetsExporterJob do
  let(:admin) { create(:administrator).user }
  let(:question) { create(:poll_question, title: "Wo fehlt ein Zebrastreifen?") }
  let(:file_name) { "poll_question_#{question.id}_answers_streets_2026-03-04-09-30.csv" }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  before do
    ActionMailer::Base.deliveries.clear
    create(:poll_question_answer, question: question, title: "Ja", given_order: 1)
    create(:poll_question_answer, question: question, title: "Nein", given_order: 2)
    create(:registered_address, street_name: "Hauptstraße")
  end

  def mailed_attachment
    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq [admin.email]
    mail.attachments.first
  end

  it "mails the question title and the answer titles as header and one row per street" do
    described_class.perform_now(admin.id, question.id)

    expect(mailed_attachment.filename).to eq file_name
    lines = mailed_attachment.body.decoded.force_encoding("UTF-8").lines.map(&:chomp)
    expect(lines.first).to eq %("Wo fehlt ein Zebrastreifen?";"Ja";"Nein")
    expect(lines).to include %("Hauptstraße";"0";"0")
  end

  it "leaves no file of the export on the server" do
    described_class.perform_now(admin.id, question.id)

    expect(File.exist?(Rails.root.join("tmp", file_name))).to be false
  end

  it "fails for an unknown question without mailing anything" do
    expect { described_class.perform_now(admin.id, 0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "fails for an unknown exporting user" do
    expect { described_class.perform_now(0, question.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
