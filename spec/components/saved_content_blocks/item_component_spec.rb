require "rails_helper"

describe SavedContentBlocks::ItemComponent do
  let(:saved_content_block) { create(:saved_content_block, content: "<p>Reusable block</p>") }
  let(:item) { page.find(".js-saved-content-block-item") }

  def saved_text(key)
    I18n.t("custom.projekt.content_block_templates_selector.saved_content_blocks.#{key}")
  end

  it "shows the block as a tile without a name" do
    render_inline SavedContentBlocks::ItemComponent.new(saved_content_block: saved_content_block)

    expect(item["data-saved-content-block-id"]).to eq saved_content_block.id.to_s
    expect(item).to have_css(".custom-content-template--item.-unnamed")
    expect(item).to have_css(".js-add-new-content-block .js-content-block-template-content p",
                             text: "Reusable block")
    expect(item).to have_button(I18n.t("custom.projekt.content_block_templates_selector.insert_block"))
  end

  it "offers editing, deleting and copying with names" do
    render_inline SavedContentBlocks::ItemComponent.new(saved_content_block: saved_content_block)

    expect(item).to have_css("button.js-edit-saved-content-block[aria-label='#{saved_text("edit")}']")
    expect(item).to have_css("button.js-delete-saved-content-block[aria-label='#{saved_text("delete")}']")
    expect(item).to have_css("button.js-copy-content-block-template")
  end

  it "keeps the editor and its controls for editing" do
    render_inline SavedContentBlocks::ItemComponent.new(saved_content_block: saved_content_block)

    expect(item).to have_css("textarea[name='content']", visible: :all)
    expect(item).to have_css("button.js-update-saved-content-block", text: saved_text("save"), visible: :all)
    expect(item).to have_css("button.js-cancel-update-saved-content-block",
                             text: saved_text("cancel"), visible: :all)
  end
end
