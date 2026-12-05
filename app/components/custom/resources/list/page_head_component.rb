# frozen_string_literal: true

# The head of an overview page: its title and, below it, the introduction the editors can
# change as a content block. Every overview page takes it from here, so the title keeps the
# same room above and below on all of them and the introduction has one width and one place.
# A phone shows the list right below the title: the introduction is left out there.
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

  def intro_text
    helpers.render_custom_block(@intro_block, default_content: @intro_default)
  end
end
