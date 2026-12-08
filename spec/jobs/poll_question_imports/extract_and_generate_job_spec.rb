require "rails_helper"

describe PollQuestionImports::ExtractAndGenerateJob do
  let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
  let(:author) { create(:user) }
  let(:extracted_text) { nil }
  let(:question_import) do
    PollQuestionImport.create!(projekt_phase: projekt_phase, author: author, extracted_text: extracted_text)
  end
  let(:questions) { [{ "title" => "Wie wichtig ist Ihnen der Radweg?", "vote_type" => "unique" }] }

  before do
    question_import.source_files.attach(io: StringIO.new("Inhalt"), filename: "fragen.txt", content_type: "text/plain")

    allow(AttachmentUpload).to receive(:open).and_yield(double("upload"))
    allow(DocumentTextExtractor).to receive(:call).and_return(ServiceResult.success(text: "Fragebogentext"))
    allow(PollQuestionImports::GenerateService).to receive(:call)
      .and_return(ServiceResult.success(poll_questions: questions))
    allow(Sentry).to receive(:capture_exception)
  end

  context "when no text has been extracted yet" do
    it "marks the import as extracting while the files are read" do
      statuses = []
      allow(DocumentTextExtractor).to receive(:call) do
        statuses << PollQuestionImport.find(question_import.id).status
        ServiceResult.success(text: "Fragebogentext")
      end

      described_class.perform_now(question_import.id)

      expect(statuses).to eq ["extracting"]
    end

    it "stores the extracted text with the default content locale" do
      described_class.perform_now(question_import.id)

      expect(question_import.reload).to have_attributes(extracted_text: "Fragebogentext", content_locale: "de")
    end

    it "joins the text of several files with a separator" do
      question_import.source_files.attach(io: StringIO.new("Mehr"), filename: "anlage.txt", content_type: "text/plain")
      allow(DocumentTextExtractor).to receive(:call)
        .and_return(ServiceResult.success(text: "Erster Text"), ServiceResult.success(text: "Zweiter Text"))

      described_class.perform_now(question_import.id)

      expect(question_import.reload.extracted_text).to eq "Erster Text\n\n---\n\nZweiter Text"
    end

    it "fails the import without raising when a file cannot be read" do
      allow(DocumentTextExtractor).to receive(:call).and_return(ServiceResult.failure(error: "unlesbar"))

      expect { described_class.perform_now(question_import.id) }.not_to raise_error

      expect(question_import.reload).to have_attributes(
        status: "failed",
        error_message: I18n.t(
          "adm.projekts.poll_question_imports.errors.extract_file_failed", filename: "fragen.txt", message: "unlesbar"
        )
      )
      expect(PollQuestionImports::GenerateService).not_to have_received(:call)
    end
  end

  context "when the text has already been extracted" do
    let(:extracted_text) { "Vorhandener Text" }

    it "skips the extraction and keeps the text" do
      described_class.perform_now(question_import.id)

      expect(DocumentTextExtractor).not_to have_received(:call)
      expect(question_import.reload.extracted_text).to eq "Vorhandener Text"
    end

    it "generates the questions from the stored text" do
      described_class.perform_now(question_import.id)

      expect(PollQuestionImports::GenerateService).to have_received(:call).with(question_import: question_import)
    end
  end

  it "marks the import as processing while the questions are generated" do
    statuses = []
    allow(PollQuestionImports::GenerateService).to receive(:call) do
      statuses << PollQuestionImport.find(question_import.id).status
      ServiceResult.success(poll_questions: questions)
    end

    described_class.perform_now(question_import.id)

    expect(statuses).to eq ["processing"]
  end

  it "stores the generated questions and marks the import as completed" do
    question_import.update!(error_message: "alter Fehler")

    described_class.perform_now(question_import.id)

    expect(question_import.reload).to have_attributes(status: "completed", result: questions, error_message: nil)
  end

  it "fails the import without raising when the generation returns a failure" do
    allow(PollQuestionImports::GenerateService).to receive(:call)
      .and_return(ServiceResult.failure(error: "KI nicht verfügbar"))

    expect { described_class.perform_now(question_import.id) }.not_to raise_error

    expect(question_import.reload).to have_attributes(status: "failed", error_message: "KI nicht verfügbar")
    expect(question_import.result).to be_nil
  end

  it "reports an unexpected error to Sentry, marks the import as failed and re-raises" do
    error = StandardError.new("boom")
    allow(PollQuestionImports::GenerateService).to receive(:call).and_raise(error)

    expect { described_class.perform_now(question_import.id) }.to raise_error(StandardError, "boom")

    expect(Sentry).to have_received(:capture_exception)
      .with(error, extra: { poll_question_import_id: question_import.id })
    expect(question_import.reload).to have_attributes(status: "failed", error_message: "boom")
  end

  it "re-raises RecordNotFound for an import that no longer exists" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(PollQuestionImports::GenerateService).not_to have_received(:call)
  end
end
