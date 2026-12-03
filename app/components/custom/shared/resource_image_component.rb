# frozen_string_literal: true

class Shared::ResourceImageComponent < ApplicationComponent
  delegate :show_image_thumbnail?, to: :helpers

  def initialize(
    image_url:, resource:, image_placeholder_icon_class:,
    image_url_2x: nil, placeholder_hint: nil, ai_generated: false,
    credits: nil, map_image: nil, map_marker: nil
  )
    @image_url = image_url
    @image_url_2x = image_url_2x
    @resource = resource
    @image_placeholder_icon_class = image_placeholder_icon_class
    @placeholder_hint = placeholder_hint
    @ai_generated = ai_generated
    @credits = credits
    @map_image = map_image
    @map_marker = map_marker || {}
  end

  def show_image?
    @image_url.present? && show_image_thumbnail?(@resource)
  end

  # Without a photo the crop of the map stands in, where the resource has one.
  def show_map_image?
    !show_image? && @map_image.present?
  end

  # With a photo the map waits behind it; the button on the image brings it in.
  def show_map_toggle?
    show_image? && @map_image.present?
  end

  # The marker the maps draw (custom/maps.scss): colour of the sentiment,
  # symbol of the label.
  def map_pin
    color = @map_marker[:color].presence
    icon = @map_marker[:icon].presence || "circle"

    tag.div(class: "map-marker resource-image--map-pin", "aria-hidden": true) do
      tag.div(class: "map-icon icon-#{icon}", style: ("background-color: #{color}" if color))
    end
  end

  def alt_text
    return "" unless @resource.respond_to?(:title)

    @resource.class.model_name.human + ": " + @resource.title
  end
end
