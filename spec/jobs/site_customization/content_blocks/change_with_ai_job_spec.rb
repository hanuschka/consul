require "rails_helper"

describe SiteCustomization::ContentBlocks::ChangeWithAiJob do
  let(:projekt) { create(:projekt) }
  let(:options) do
    {
      "instructions" => "Kürzer formulieren",
      "content_block_html" => "<p>Alt</p>",
      "title" => "Titel",
      "subtitle" => "Untertitel",
      "projekt_id" => projekt.id,
      "use_full_projekt_context" => true,
      "allow_text_modification" => false,
      "text_locale" => "de"
    }
  end
  let(:content_block) do
    create(
      :site_customization_content_block,
      projekt: projekt,
      body: "<p>Alt</p>",
      ai_generation_data: { "status" => "pending", "mode" => "replace", "options" => options }
    )
  end

  def stored_data
    SiteCustomization::ContentBlock.unscoped.find(content_block.id).ai_generation_data
  end

  before do
    allow(Ai::EditContentBlock).to receive(:call).and_return("<p>Neu</p>")
  end

  it "returns without calling the AI when the block no longer exists" do
    described_class.perform_now(0)

    expect(Ai::EditContentBlock).not_to have_received(:call)
  end

  it "passes the stored options to the edit service" do
    described_class.perform_now(content_block.id)

    expect(Ai::EditContentBlock).to have_received(:call).with(
      "Kürzer formulieren", "<p>Alt</p>", "Titel", "Untertitel",
      projekt: projekt,
      use_full_projekt_context: true,
      allow_text_modification: false,
      text_locale: "de"
    )
  end

  it "passes no projekt when the stored projekt id is blank" do
    data = content_block.ai_generation_data.merge("options" => options.merge("projekt_id" => nil))
    content_block.update_column(:ai_generation_data, data)

    described_class.perform_now(content_block.id)

    expect(Ai::EditContentBlock).to have_received(:call).with(
      "Kürzer formulieren", "<p>Alt</p>", "Titel", "Untertitel",
      projekt: nil,
      use_full_projekt_context: true,
      allow_text_modification: false,
      text_locale: "de"
    )
  end

  it "marks the block as processing in the generating step while the AI runs" do
    seen = []
    allow(Ai::EditContentBlock).to receive(:call) do
      seen << stored_data.slice("status", "step")
      "<p>Neu</p>"
    end

    described_class.perform_now(content_block.id)

    expect(seen).to eq [{ "status" => "processing", "step" => "generating" }]
  end

  it "stores the result html and marks the block as completed" do
    described_class.perform_now(content_block.id)

    expect(stored_data).to include("status" => "completed", "result_html" => "<p>Neu</p>")
  end

  it "does not touch the body of the block" do
    described_class.perform_now(content_block.id)

    expect(content_block.reload.body).to eq "<p>Alt</p>"
  end

  it "does not write the result when the block was cancelled meanwhile" do
    allow(Ai::EditContentBlock).to receive(:call) do
      cancelled = stored_data.merge("status" => "cancelled")
      content_block.update_column(:ai_generation_data, cancelled)
      "<p>Neu</p>"
    end

    described_class.perform_now(content_block.id)

    expect(stored_data["status"]).to eq "cancelled"
    expect(stored_data).not_to have_key("result_html")
  end

  it "marks the block as failed with the generic message when the AI returns nothing" do
    allow(Ai::EditContentBlock).to receive(:call).and_return("")

    described_class.perform_now(content_block.id)

    expect(stored_data["status"]).to eq "failed"
    expect(stored_data["error"]).to eq("message" => I18n.t("ai.errors.generation_failed"))
    expect(stored_data).not_to have_key("result_html")
  end

  it "marks the block as failed with the error message and does not re-raise" do
    allow(Ai::EditContentBlock).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(content_block.id) }.not_to raise_error

    expect(stored_data["status"]).to eq "failed"
    expect(stored_data["error"]).to eq("message" => "boom")
  end
end
