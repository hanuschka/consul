require "rails_helper"

describe CsvServices::FormularAnswersExporter do
  let(:formular) { create(:formular_phase).formular }
  let!(:field) { formular.formular_fields.create!(name: "Anliegen", kind: "string") }
  let(:submitter) { create(:user, email: "erika@example.org") }

  def answer_with(text, **attributes)
    formular.formular_answers.create!(answers: { field.key => text }, **attributes)
  end

  def export
    CSV.parse(described_class.call(formular), col_sep: ";", headers: true)
  end

  it "has one column for each field, followed by who sent the answer and when" do
    answer_with("Bitte um Rückruf")

    expect(export.headers).to eq ["Anliegen", "Submitter ID", "Submitter Email", "Submitted At"]
  end

  it "exports the answer with the user id and the email address of the sender" do
    answer_with("Bitte um Rückruf", submitter: submitter, original_submitter_email: "erika@example.org")

    row = export.first

    expect(row["Anliegen"]).to eq "Bitte um Rückruf"
    expect(row["Submitter ID"]).to eq submitter.id.to_s
    expect(row["Submitter Email"]).to eq "erika@example.org"
  end

  it "keeps the email address of an answer that belongs to no account" do
    answer_with("Bitte um Rückruf", original_submitter_email: "gast@example.org")

    row = export.first

    expect(row["Submitter ID"]).to be_blank
    expect(row["Submitter Email"]).to eq "gast@example.org"
  end

  it "guards an answer that starts like a spreadsheet formula" do
    answer_with("=SUM(A1:A9)")

    expect(export.first["Anliegen"]).to eq "^SUM(A1:A9)"
  end
end
