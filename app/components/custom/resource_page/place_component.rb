# frozen_string_literal: true

# The place of an entry: a strip of map from edge to edge, at the foot of the sheet of a
# detail page (ResourcePage::SheetComponent) or as a card of its own. Searching and finding
# oneself wait in the larger view, which grows out of the strip.
class ResourcePage::PlaceComponent < ApplicationComponent
  attr_reader :resource, :map_options, :heading_text, :address

  # framed:       the strip is a card of its own; false where a card around it exists already
  # heading:      the name of the block for who does not see the map; false where the page names it
  # heading_text: a visible name above the map ("Ungefähre Lage"), with the address below it
  # Everything else goes to the map (Shared::MapComponent).
  # anchor:       the id of the block, where something on the page leads to it
  def initialize(resource:, framed: true, heading: true, heading_level: 2, heading_text: nil,
                 address: nil, anchor: nil, **map_options)
    @anchor = anchor
    @resource = resource
    @framed = framed
    @heading = heading
    @heading_level = heading_level
    @heading_text = heading_text
    @address = address
    @map_options = map_options
  end

  def heading?
    @heading
  end

  def head?
    heading_text.present?
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def classes
    # The map does not print; a visible name and address above it do.
    ["dt-detail-place", ("-alone" if @framed), ("-with-head" if head?), ("not-print" unless head?)].compact
  end

  def title
    resource.try(:title).presence || resource.try(:name)
  end
end
