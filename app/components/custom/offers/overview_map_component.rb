# frozen_string_literal: true

class Offers::OverviewMapComponent < ApplicationComponent
  NOTE_ID = "offers-map-note"
  PANEL_ID = "offers-map-panel"
  COLLAPSED_COOKIE = "offers_map_collapsed"

  attr_reader :overview_map

  def initialize(overview_map:)
    @overview_map = overview_map
  end

  def render?
    overview_map.show?
  end

  # A visitor who collapsed or expanded the map keeps that choice in a cookie,
  # like the switch between tiles and list. Until then the setting decides.
  def collapsed?
    return @collapsed if defined?(@collapsed)

    choice = helpers.cookies[COLLAPSED_COOKIE]
    @collapsed = %w[true false].include?(choice) ? choice == "true" : Setting["offers.map_collapsed"].present?
  end

  def toggle_label
    collapsed? ? show_label : hide_label
  end

  def show_label
    t("custom.offers.index.overview_map.show")
  end

  def hide_label
    t("custom.offers.index.overview_map.hide")
  end

  def rendering_library
    @rendering_library ||= map_location.rendering_library == "mapbox" ? "mapbox" : "leaflet"
  end

  def map_data
    data = {
      library: rendering_library,
      bounds: overview_map.bounds,
      latitude: overview_map.center&.dig(:latitude) || map_location.latitude || Setting["map.latitude"],
      longitude: overview_map.center&.dig(:longitude) || map_location.longitude || Setting["map.longitude"],
      zoom: map_location.zoom || Setting["map.zoom"],
      markers: markers,
      close_popup_label: t("custom.offers.index.overview_map.close_popup"),
      to_offer_label: t("custom.offers.index.to_offer"),
      provider_label: Offer.human_attribute_name(:provider)
    }

    if rendering_library == "mapbox"
      data[:mapbox_token] = ExternalApiKey.mapbox_public_token
      data[:mapbox_style] = map_location.mapbox_style_id.presence ||
                            Rails.application.secrets.dig(:mapbox, :style_id)
    else
      data[:tile_layer] = tile_layer
    end

    data
  end

  private

    # An offer with an image carries it into its popup, like the popups of the
    # project and proposal maps do. While images are switched off, and for an
    # offer without one, the popup shows the card without an image.
    def markers
      collection = overview_map.markers
      return collection unless helpers.offers_images?

      images = overview_map.images_by_offer_id
      return collection if images.empty?

      features = collection[:features].map do |feature|
        image = images[feature[:properties][:id]]

        image ? feature.merge(properties: feature[:properties].merge(popup_image(image))) : feature
      end

      collection.merge(features: features)
    end

    def popup_image(image)
      variant = image.attachment_variant(
        resize_to_fill: MapLocation::MAP_POPUP_STANDARD_IMAGE_SIZE,
        format: "jpeg",
        saver: { interlace: "JPEG", quality: 80 }
      )

      {
        image_url: helpers.url_for(variant),
        image_ai_label_html: helpers.ai_image_label_html(image),
        image_credit_html: helpers.image_credit_html(image)
      }.compact
    end

    def map_location
      @map_location ||= MapLocation.default
    end

    def tile_layer
      layer = MapLayer.default.where(base: true).first
      return if layer.nil?

      {
        protocol: layer.protocol,
        provider: layer.provider,
        attribution: layer.attribution,
        layer_names: layer.layer_names,
        transparent: layer.transparent,
        opacity: layer.opacity&.to_f
      }
    end
end
