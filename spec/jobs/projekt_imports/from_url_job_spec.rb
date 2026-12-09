require "rails_helper"

describe ProjektImports::FromUrlJob do
  let(:source_url) { "https://beteiligung.example.org/projekte/radweg" }
  let(:final_url) { "https://beteiligung.example.org/projekte/radweg-nord" }
  let(:projekt_import) do
    create(:projekt_import, source_kind: "url", source_url: source_url, additional_user_instructions: "Kurz halten")
  end
  let(:ai_result) { { "name" => "Radweg Nord", "content_blocks" => [] } }

  let(:fetch_result) { ServiceResult.success(html: "<p>Radweg</p>", final_url: final_url) }
  let(:text_result) { ServiceResult.success(text: "Radweg Nord", hidden_content_removed: false) }
  let(:process_result) { ServiceResult.success(ai_result: ai_result, text_truncated: false) }

  before do
    allow(ProjektImports::FetchUrlService).to receive(:call).and_return(fetch_result)
    allow(ProjektImports::ExtractHtmlTextService).to receive(:call).and_return(text_result)
    allow(ProjektImports::RecentOpeningTemplateIdsQuery).to receive(:call).and_return([])
    allow(ProjektImports::ProcessWithAiService).to receive(:call).and_return(process_result)
    allow(ProjektImports::StartChatService).to receive(:call)
    allow(Sentry).to receive(:capture_exception)
  end

  it "fetches the stored url and extracts the text of the fetched page" do
    described_class.perform_now(projekt_import.id)

    expect(ProjektImports::FetchUrlService).to have_received(:call).with(source_url: source_url)
    expect(ProjektImports::ExtractHtmlTextService).to have_received(:call)
      .with(html: "<p>Radweg</p>", source_url: final_url)
  end

  it "marks the import as extracting while the page is fetched" do
    statuses = []
    allow(ProjektImports::FetchUrlService).to receive(:call) do
      statuses << ProjektImport.find(projekt_import.id).status
      fetch_result
    end

    described_class.perform_now(projekt_import.id)

    expect(statuses).to eq ["extracting"]
  end

  it "stores the extracted text with the default content locale and marks the import as processing" do
    statuses = []
    allow(ProjektImports::ProcessWithAiService).to receive(:call) do
      statuses << ProjektImport.find(projekt_import.id).status
      process_result
    end

    described_class.perform_now(projekt_import.id)

    expect(statuses).to eq ["processing"]
    expect(projekt_import.reload).to have_attributes(extracted_text: "Radweg Nord", content_locale: "de")
  end

  it "analyses the text without source images and labels it with the final url" do
    described_class.perform_now(projekt_import.id)

    expect(ProjektImports::ProcessWithAiService).to have_received(:call).with(
      text: "Radweg Nord",
      additional_user_instructions: "Kurz halten",
      response_language: "German",
      source_images: [],
      source_label: final_url,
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

  it "adds an analysis warning when hidden content was removed" do
    allow(ProjektImports::ExtractHtmlTextService).to receive(:call)
      .and_return(ServiceResult.success(text: "Radweg Nord", hidden_content_removed: true))

    described_class.perform_now(projekt_import.id)

    expect(projekt_import.reload.warnings).to contain_exactly(
      a_hash_including(
        "message" => I18n.t("adm.projekts.imports.warnings.hidden_content_removed"),
        "stage" => "analysis"
      )
    )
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

  it "fails the import at the fetch step without raising when the page cannot be fetched" do
    allow(ProjektImports::FetchUrlService).to receive(:call).and_return(
      ServiceResult.failure(error: "Seite nicht erreichbar", error_details: { "reason" => "timeout" })
    )

    expect { described_class.perform_now(projekt_import.id) }.not_to raise_error

    expect(projekt_import.reload).to have_attributes(
      status: "failed", failure_stage: "fetch_url", error_message: "Seite nicht erreichbar"
    )
    expect(projekt_import.error_details).to eq("reason" => "timeout")
    expect(ProjektImports::ExtractHtmlTextService).not_to have_received(:call)
  end

  it "fails the import at the html extraction step without raising when no text can be extracted" do
    allow(ProjektImports::ExtractHtmlTextService).to receive(:call).and_return(
      ServiceResult.failure(error: "Kein Text gefunden", error_details: { "reason" => "empty" })
    )

    expect { described_class.perform_now(projekt_import.id) }.not_to raise_error

    expect(projekt_import.reload).to have_attributes(
      status: "failed", failure_stage: "extract_html", error_message: "Kein Text gefunden"
    )
    expect(projekt_import.error_details).to eq("reason" => "empty")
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
      .with(error, extra: { projekt_import_id: projekt_import.id, stage: "from_url_job" })
    expect(projekt_import.reload).to have_attributes(
      status: "failed", failure_stage: "processing", error_message: "boom"
    )
    expect(projekt_import.error_details).to include("error_class" => "StandardError")
  end

  it "re-raises RecordNotFound for an import that no longer exists" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(ProjektImports::FetchUrlService).not_to have_received(:call)
  end
end
