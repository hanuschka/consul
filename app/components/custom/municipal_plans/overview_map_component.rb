# frozen_string_literal: true

class MunicipalPlans::OverviewMapComponent < ApplicationComponent
  NOTE_ID = "municipal-plans-map-note"
  PANEL_ID = "municipal-plans-map-panel"
  COLLAPSED_COOKIE = "municipal_plans_map_collapsed"

  # The switch "Karte" in the head of the list shows and hides the map
  # (Resources::List::MapPanelComponent).
  def self.map_switch
    { id: PANEL_ID, cookie: COLLAPSED_COOKIE }
  end

  attr_reader :overview_map

  def initialize(overview_map:)
    @overview_map = overview_map
  end

  def render?
    overview_map.show?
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
      areas: overview_map.areas,
      markers: markers,
      close_popup_label: t("custom.municipal_plans.index.overview_map.close_popup"),
      to_plan_label: t("custom.municipal_plans.index.overview_map.to_plan")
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

    # Every marker carries the card its popup shows (MapPopupCardsHelper#map_popup_card).
    def markers
      collection = overview_map.markers
      plans = popup_plans(collection)

      features = collection[:features].map do |feature|
        card = helpers.map_popup_card(plans[feature[:properties][:id]])

        card ? feature.merge(properties: feature[:properties].merge(card: card)) : feature
      end

      collection.merge(features: features)
    end

    def popup_plans(collection)
      ids = collection[:features].map { |feature| feature[:properties][:id] }

      MunicipalPlan.where(id: ids)
                   .includes(:translations, :districts, topics: :translations,
                                                        image: { attachment_attachment: :blob })
                   .index_by(&:id)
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
