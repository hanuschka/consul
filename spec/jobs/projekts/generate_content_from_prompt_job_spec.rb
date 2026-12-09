require "rails_helper"

describe Projekts::GenerateContentFromPromptJob do
  let(:projekt) { create(:projekt) }

  before do
    allow(ProjektContentBlocks::AiGenerateWithPrompt).to receive(:call)
  end

  it "delegates to the prompt generation service with the projekt" do
    described_class.perform_now(projekt.id)

    expect(ProjektContentBlocks::AiGenerateWithPrompt).to have_received(:call).with(projekt: projekt)
  end

  it "leaves the import status to the service on success" do
    described_class.perform_now(projekt.id)

    expect(projekt.reload.import_file_status).to eq "never_run"
  end

  it "marks the import as failed with a generic message and re-raises when the service fails" do
    allow(ProjektContentBlocks::AiGenerateWithPrompt).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(projekt.id) }.to raise_error(StandardError, "boom")

    projekt.reload
    expect(projekt.import_file_status).to eq "failed"
    expect(projekt.import_file_data).to eq(
      "error" => { "message" => I18n.t("custom.projekt_content_blocks.ai_generate_with_prompt.unexpected_error") }
    )
  end

  it "raises NoMethodError instead of RecordNotFound for a projekt that no longer exists" do
    # pins today's behaviour: the rescue calls update_columns on the nil projekt and masks the lookup error
    expect { described_class.perform_now(0) }.to raise_error(NoMethodError)

    expect(ProjektContentBlocks::AiGenerateWithPrompt).not_to have_received(:call)
  end
end
