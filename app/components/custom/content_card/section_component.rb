# frozen_string_literal: true

# Frame of a system tile on the homepage and on landing pages. Every tile gets the same head:
# heading on the left, on the right an optional filter, the link to the full list and the
# buttons that page through a row of cards.
class ContentCard::SectionComponent < ApplicationComponent
  # The tiles always show cards. They read a cookie of their own that nothing sets, so the
  # switch of the overview pages (cookie "resources_view") cannot turn them into rows.
  VIEW_COOKIE = "home_tiles_view"

  renders_one :filter

  def initialize(title:, more_url: nil, kind: nil, row: true)
    @title = title
    @more_url = more_url
    @kind = kind
    @row = row
  end

  private

    def heading_id
      @heading_id ||= "home-tile-#{SecureRandom.hex(4)}"
    end

    def css_classes
      [
        "home-tile",
        "js-home-tile",
        ("-#{@kind.to_s.dasherize}" if @kind.present?),
        ("-row" if @row)
      ].compact.join(" ")
    end
end
