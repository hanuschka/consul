# frozen_string_literal: true

# The place of an entry on a detail page that has no sheet yet: the same strip of map that
# closes the sheet of a proposal (ResourcePage::SheetComponent). Searching and finding
# oneself wait in the larger view, which grows out of the strip.
class ResourcePage::PlaceComponent < ApplicationComponent
  attr_reader :resource, :map_options

  # framed:  the strip is a card of its own; false where a card around it exists already
  # heading: the name of the block for who does not see the map; false where the page names it
  # Everything else goes to the map (Shared::MapComponent).
  def initialize(resource:, framed: true, heading: true, heading_level: 2, **map_options)
    @resource = resource
    @framed = framed
    @heading = heading
    @heading_level = heading_level
    @map_options = map_options
  end

  def heading?
    @heading
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def classes
    ["dt-detail-place", ("-alone" if @framed), "not-print"]
  end

  def title
    resource.try(:title).presence || resource.try(:name)
  end
end
