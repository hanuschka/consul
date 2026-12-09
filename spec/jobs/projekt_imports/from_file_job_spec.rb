require "rails_helper"

describe ProjektImports::FromFileJob do
  let(:projekt_import) do
    create(:projekt_import, source_kind: "file", additional_user_instructions: "Kurz halten")
  end
  let(:ai_result) { { "name" => "Radweg Nord", "content_blocks" => [] } }
  let(:source_images) { [{ "filename" => "bild.png" }] }

  let(:extract_result) { ServiceResult.success(text: "Beschlusstext") }
  let(:images_result) { ServiceResult.success(source_images: source_images) }
  let(:process_result) { ServiceResult.success(ai_result: ai_result, text_truncated: false) }

  def attach_file(filename)
    projekt_import.source_files.attach(io: StringIO.new("Inhalt"), filename: filename, content_type: "text/plain")
  end

  before do
    attach_file("beschluss.txt")

    allow(AttachmentUpload).to receive(:open).and_yield(double("upload"))
    allow(DocumentTextExtractor).to receive(:call).and_return(extract_result)
    allow(ProjektImports::ExtractSourceImagesService).to receive(:call).and_return(images_result)
    allow(ProjektImports::RecentOpeningTemplateIdsQuery).to receive(:call).and_return([])
    allow(ProjektImports::ProcessWithAiService).to receive(:call).and_return(process_result)
    allow(ProjektImports::StartChatService).to receive(:call)
    allow(Sentry).to receive(:capture_exception)
  end

  it "marks the import as extracting while the files are read" do
    statuses = []
    allow(DocumentTextExtractor).to receive(:call) do
      statuses << ProjektImport.find(projekt_import.id).status
      extract_result
    end

    described_class.perform_now(projekt_import.id)

    expect(statuses).to eq ["extracting"]
  end

  it "stores the extracted text with the default content locale and marks the import as processing" do
    statuses = []
    allow(ProjektImports::ExtractSourceImagesService).to receive(:call) do
      statuses << ProjektImport.find(projekt_import.id).status
      images_result
    end

    described_class.perform_now(projekt_import.id)

    expect(statuses).to eq ["processing"]
    expect(projekt_import.reload).to have_attributes(extracted_text: "Beschlusstext", content_locale: "de")
  end

  it "joins the text of several files with a separator" do
    attach_file("anlage.txt")
    allow(DocumentTextExtractor).to receive(:call)
      .and_return(ServiceResult.success(text: "Erster Text"), ServiceResult.success(text: "Zweiter Text"))

    described_class.perform_now(projekt_import.id)

    expect(projekt_import.reload.extracted_text).to eq "Erster Text\n\n---\n\nZweiter Text"
  end

  it "extracts the source images before the analysis" do
    described_class.perform_now(projekt_import.id)

    expect(ProjektImports::ExtractSourceImagesService).to have_received(:call).with(projekt_import: projekt_import)
  end

  it "analyses the text with the extracted source images and the file names as label" do
    attach_file("anlage.txt")
    allow(DocumentTextExtractor).to receive(:call).and_return(ServiceResult.success(text: "Text"))

    described_class.perform_now(projekt_import.id)

    expect(ProjektImports::ProcessWithAiService).to have_received(:call).with(
      text: "Text\n\n---\n\nText",
      additional_user_instructions: "Kurz halten",
      response_language: "German",
      source_images: source_images,
      source_label: "beschluss.txt, anlage.txt",
      recent_opening_template_ids: [],
      platform_guidelines: an_instance_of(ProjektImports::PlatformGuidelines)
    )
  end

  it "stores the AI result and starts the chat" do
    described_class.perform_now(projekt_import.id)

    expect(projekt_import.reload.ai_result).to eq ai_result
    expect(ProjektImports::StartChatService).to have_received(:call)
      .with(projekt_import: projekt_import, text_truncated: false)
  end

  it "adds an analysis warning when invisible characters were removed from the text" do
    allow(DocumentTextExtractor).to receive(:call).and_return(ServiceResult.success(text: "Be\u200Bschluss"))

    described_class.perform_now(projekt_import.id)

    expect(projekt_import.reload.warnings).to contain_exactly(
      a_hash_including(
        "message" => I18n.t("adm.projekts.imports.warnings.hidden_content_removed"),
        "stage" => "analysis"
      )
    )
    expect(projekt_import.extracted_text).to eq "Beschluss"
  end

  it "adds an analysis warning and passes the flag on when the text was truncated" do
    allow(ProjektImports::ProcessWithAiService).to receive(:call).and_return(
      ServiceResult.success(
        ai_result: ai_result, text_truncated: true, analyzed_text_length: 100, original_text_length: 200
      )
    )

    described_class.perform_now(projekt_import.id)

    expect(projekt_import.reload.warnings).to contain_exactly(
      a_hash_including("message" => "input_truncated: analyzed 100 of 200 chars", "stage" => "analysis")
    )
    expect(ProjektImports::StartChatService).to have_received(:call)
      .with(projekt_import: projekt_import, text_truncated: true)
  end

  it "fails the import at the extract step without raising when a file cannot be read" do
    allow(DocumentTextExtractor).to receive(:call).and_return(ServiceResult.failure(error: "unlesbar"))

    expect { described_class.perform_now(projekt_import.id) }.not_to raise_error

    expect(projekt_import.reload).to have_attributes(
      status: "failed",
      failure_stage: "extract",
      error_message: I18n.t(
        "adm.projekts.imports.errors.extract_file_failed", filename: "beschluss.txt", message: "unlesbar"
      )
    )
    expect(ProjektImports::ProcessWithAiService).not_to have_received(:call)
  end

  it "fails the import at the AI step without raising when the analysis fails" do
    allow(ProjektImports::ProcessWithAiService).to receive(:call).and_return(
      ServiceResult.failure(error: "KI nicht verfügbar", error_details: { "reason" => "ai_down" })
    )

    expect { described_class.perform_now(projekt_import.id) }.not_to raise_error

    expect(projekt_import.reload).to have_attributes(
      status: "failed", failure_stage: "ai_processing", error_message: "KI nicht verfügbar"
    )
    expect(projekt_import.error_details).to eq("reason" => "ai_down")
    expect(ProjektImports::StartChatService).not_to have_received(:call)
  end

  it "reports an unexpected error to Sentry, marks the import as failed and re-raises" do
    error = StandardError.new("boom")
    allow(ProjektImports::ProcessWithAiService).to receive(:call).and_raise(error)

    expect { described_class.perform_now(projekt_import.id) }.to raise_error(StandardError, "boom")

    expect(Sentry).to have_received(:capture_exception)
      .with(error, extra: { projekt_import_id: projekt_import.id, stage: "from_file_job" })
    expect(projekt_import.reload).to have_attributes(
      status: "failed", failure_stage: "processing", error_message: "boom"
    )
    expect(projekt_import.error_details).to include("error_class" => "StandardError")
  end

  it "re-raises RecordNotFound for an import that no longer exists" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(DocumentTextExtractor).not_to have_received(:call)
  end
end
