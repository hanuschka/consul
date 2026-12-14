class SavedContentBlocks::ItemComponent < ApplicationComponent
  def initialize(saved_content_block:)
    @saved_content_block = saved_content_block
  end

  private

    def saved_text(key)
      t("custom.projekt.content_block_templates_selector.saved_content_blocks.#{key}")
    end
end
