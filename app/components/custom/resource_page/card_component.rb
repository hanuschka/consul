# frozen_string_literal: true

# A card of the side column of a detail page: a heading, what the card says (content) and
# its rows (ResourcePage::RowComponent), each a way to go on. The card of the author's own
# entry, the contact person, the links of a Vorhaben: all the same card.
#
# items: rows built elsewhere (the own links of ResourcePage::AsideComponent)
class ResourcePage::CardComponent < ApplicationComponent
  renders_many :rows, ResourcePage::RowComponent
  # A sentence below the rows, e.g. what a button does before it is pressed.
  renders_one :note

  attr_reader :title, :html_class, :items

  def initialize(title:, html_class: nil, items: [])
    @title = title
    @html_class = html_class
    @items = items
  end

  # A row handed in is a component or the slot of another component.
  def item_html(item)
    item.respond_to?(:render_in) ? render(item) : item.to_s
  end

  def rows?
    items.any? || rows.any?
  end

  def render?
    content.present? || rows?
  end

  def classes
    ["dt-detail-card", html_class, ("-rows" if rows?)].compact
  end

  def heading_id
    @heading_id ||= "dt-detail-card-#{SecureRandom.hex(4)}"
  end
end
