require "rails_helper"

describe ProjektImports::ChatMessageJob do
  let(:projekt_import) { create(:projekt_import, status: "chatting") }
  let(:ai_chat) { AiChat.create!(resource: projekt_import) }
  let(:user_message) do
    ai_chat.ai_chat_messages.create!(role: "user", content: "Titel ändern", status: "completed")
  end

  def assistant_messages
    ai_chat.ai_chat_messages.where(role: "assistant", user_message_id: user_message.id)
  end

  before do
    allow(ProjektImports::ChatResponseService).to receive(:call)
      .and_return(ServiceResult.success(content: "Erledigt"))
  end

  it "creates the assistant message for the user message and completes it with the answer" do
    described_class.perform_now(user_message.id)

    expect(assistant_messages.count).to eq 1
    expect(assistant_messages.first).to have_attributes(content: "Erledigt", status: "completed")
  end

  it "hands the import and the assistant message to the chat response service" do
    described_class.perform_now(user_message.id)

    expect(ProjektImports::ChatResponseService).to have_received(:call)
      .with(projekt_import: projekt_import, assistant_message: assistant_messages.first)
  end

  it "marks the chat as running only while the answer is generated" do
    seen = []
    allow(ProjektImports::ChatResponseService).to receive(:call) do |**kwargs|
      seen << [ai_chat.reload.running, AiChatMessage.find(kwargs[:assistant_message].id).status]
      ServiceResult.success(content: "Erledigt")
    end

    described_class.perform_now(user_message.id)

    expect(seen).to eq [[true, "running"]]
    expect(ai_chat.reload.running).to be false
  end

  it "reuses the assistant message of an earlier attempt and sets it back to running" do
    existing = ai_chat.ai_chat_messages.create!(
      role: "assistant", user_message_id: user_message.id, content: "Fehler", status: "error"
    )

    described_class.perform_now(user_message.id)

    expect(assistant_messages.count).to eq 1
    expect(ProjektImports::ChatResponseService).to have_received(:call)
      .with(projekt_import: projekt_import, assistant_message: existing)
    expect(existing.reload).to have_attributes(content: "Erledigt", status: "completed")
  end

  it "stores the error as message content when the service fails" do
    allow(ProjektImports::ChatResponseService).to receive(:call)
      .and_return(ServiceResult.failure(error: "KI nicht verfügbar"))

    expect { described_class.perform_now(user_message.id) }.not_to raise_error

    expect(assistant_messages.first).to have_attributes(content: "KI nicht verfügbar", status: "error")
    expect(ai_chat.reload.running).to be false
  end

  it "does not rescue an exception from the service but still releases the running flag" do
    allow(ProjektImports::ChatResponseService).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(user_message.id) }.to raise_error(StandardError, "boom")

    expect(ai_chat.reload.running).to be false
    expect(assistant_messages.first.status).to eq "running"
  end

  context "when the assistant message already carries tool activity" do
    let!(:ai_message) do
      ai_chat.ai_chat_messages.create!(
        role: "assistant", user_message_id: user_message.id, content: "", status: "running",
        tool_activity: [{ "action" => "update_fields", "details" => { "fields" => ["name"] } }]
      )
    end

    it "does not ask the model again" do
      allow(ProjektImports::AiEditJournal).to receive(:summarize).and_return(["Name geändert"])

      described_class.perform_now(user_message.id)

      expect(ProjektImports::ChatResponseService).not_to have_received(:call)
    end

    it "completes the message with a summary of the applied edits" do
      allow(ProjektImports::AiEditJournal).to receive(:summarize).and_return(["Name geändert", "Phase 1 ersetzt"])

      described_class.perform_now(user_message.id)

      expect(ai_message.reload).to have_attributes(
        status: "completed",
        content: I18n.t("adm.projekts.imports.applied_edits_message", edits: "Name geändert; Phase 1 ersetzt")
      )
    end

    it "uses the unnamed message when no edit can be summarized" do
      allow(ProjektImports::AiEditJournal).to receive(:summarize).and_return([])

      described_class.perform_now(user_message.id)

      expect(ai_message.reload).to have_attributes(
        status: "completed", content: I18n.t("adm.projekts.imports.applied_edits_message_unnamed")
      )
    end

    it "leaves an already completed message untouched" do
      ai_message.update!(status: "completed", content: "Schon fertig")
      allow(ProjektImports::AiEditJournal).to receive(:summarize)

      described_class.perform_now(user_message.id)

      expect(ai_message.reload).to have_attributes(status: "completed", content: "Schon fertig")
      expect(ProjektImports::AiEditJournal).not_to have_received(:summarize)
      expect(ProjektImports::ChatResponseService).not_to have_received(:call)
    end

    it "releases the running flag" do
      allow(ProjektImports::AiEditJournal).to receive(:summarize).and_return([])
      ai_chat.update!(running: true)

      described_class.perform_now(user_message.id)

      expect(ai_chat.reload.running).to be false
    end
  end

  it "raises RecordNotFound for a message that no longer exists" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(ProjektImports::ChatResponseService).not_to have_received(:call)
  end
end
