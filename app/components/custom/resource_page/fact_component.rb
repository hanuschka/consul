# frozen_string_literal: true

# One line of ResourcePage::FactsComponent: a small round sign, the term in bold and its
# value behind it. The value is a text or what the block gives (a value with a button that
# explains it). Without a value there is no line.
class ResourcePage::FactComponent < ApplicationComponent
  def initialize(icon:, label:, text: nil)
    @icon = icon
    @label = label
    @text = text
  end

  def render?
    value.present?
  end

  def call
    tag.li do
      safe_join([
        tag.i(class: @icon, aria: { hidden: true }),
        tag.span { safe_join([tag.b(@label), tag.span(":", class: "show-for-sr"), " ", value]) }
      ])
    end
  end

  private

    def value
      content.presence || @text
    end
end
