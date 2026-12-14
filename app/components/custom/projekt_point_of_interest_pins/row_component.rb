# frozen_string_literal: true

# One place in the list of a phase (ProjektPointOfInterestPins::ListComponent): the symbol
# of its category in the colour the map draws it with, its name, category and address, its
# text, the thumbs and a small picture. The name is a button that shows the place on the
# map. A place without a name of its own is called by its category, as in the popup.
class ProjektPointOfInterestPins::RowComponent < ApplicationComponent
  THUMBNAIL = [144, 144].freeze
  DEFAULT_ICON = "map-marker-alt"
  TEXTS = "custom.projekt_point_of_interest_pins.list"

  attr_reader :pin, :rating

  def initialize(pin:, style: nil, rating: nil)
    @pin = pin
    @style = style || {}
    @rating = rating
  end

  def category
    pin.projekt_point_of_interest_category
  end

  def title
    pin.title.presence || category&.name.presence || t("custom.map.popup.place")
  end

  def meta
    [(category&.name if pin.title.present?), pin.address.presence].compact.join(" · ")
  end

  def color
    @style["feature_color"].presence
  end

  def icon
    @style["feature_icon_name"].presence || DEFAULT_ICON
  end

  def description
    pin.description.presence
  end

  def text_id
    "dt-place-text-#{pin.id}"
  end

  def thumbnail_url
    return unless pin.image&.attachment&.attached?

    helpers.url_for(pin.image.attachment_variant(resize_to_fill: THUMBNAIL, format: "jpeg",
                                                 saver: { interlace: "JPEG", quality: 80 }))
  end

  def sides
    rating[:down].nil? ? %w[up] : %w[up down]
  end

  def vote_label(side)
    "#{t("#{PinRatingsHelper::PIN_RATING_LABELS_SCOPE}.#{side}")}: #{rating[side.to_sym]}"
  end

  def text(key, **options)
    t("#{TEXTS}.#{key}", **options)
  end
end
