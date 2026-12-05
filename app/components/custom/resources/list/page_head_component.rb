# frozen_string_literal: true

# The head of an overview page: the title and below it the introduction, in the column of
# the list. Every overview renders it, so the title keeps the same room and the introduction
# the same width everywhere (Tobias, 05.12.2026).
#
# intro_block: the key of the content block the editors write the introduction into.
# intro_default: the text shown while the editors have written none.
# intro: false where a setting switches the introduction off.
#
# On a phone the standard text stays away, the list starts below the title. A text the editors
# wrote themselves is shown there too, folded after six lines (Shared::CollapseTextComponent).
class Resources::List::PageHeadComponent < ApplicationComponent
  def initialize(title:, intro_block: nil, intro_default: nil, intro: true)
    @title = title
    @intro_block = intro_block
    @intro_default = intro_default
    @intro = intro
  end

  def intro?
    @intro && @intro_block.present?
  end

  def own_text?
    block = SiteCustomization::ContentBlock.find_custom_block(@intro_block)

    block.present? && !helpers.content_block_body_blank?(block.body)
  end

  def intro_classes
    classes = ["flex-layout", "padding-on-mobile"]
    classes << "hide-on-mobile" unless own_text?
    classes.join(" ")
  end

  def intro_text
    helpers.render_custom_block(@intro_block, default_content: @intro_default)
  end
end
