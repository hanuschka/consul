# frozen_string_literal: true

# The card "Information" in the side column of an overview page. It stands only where the
# editors wrote a text of their own into its content block: the standard texts said what the
# introduction above the list says, that is where a page explains itself (Tobias, 05.12.2026).
# A new instance shows no card, a running one keeps the text its editors wrote.
class Sidebar::InformationCardComponent < ApplicationComponent
  def initialize(block:)
    @block = block
  end

  def render?
    helpers.custom_block_text?(@block)
  end

  private

    # A block switched off reaches only its editors; the "Nutzeransicht" hides the card with it.
    def class_name
      block = SiteCustomization::ContentBlock.find_custom_block(@block)
      "js-studio-hide-on-preview" unless block&.publicly_visible?
    end
end
