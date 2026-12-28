class MapData::PointOfInterestPhase < ApplicationService
  RESOURCE_TYPE = "projekt_point_of_interest_pin".freeze

  def initialize(projekt_phase:, category_ids: nil)
    @projekt_phase = projekt_phase
    @category_ids = Array(category_ids).compact_blank.map(&:to_i)
  end

  def call
    return empty_collection if @projekt_phase.blank?

    map_locations = MapLocation.where(
      mappable_type: "ProjektPointOfInterestPin",
      mappable_id: @projekt_phase.projekt_point_of_interest_pins.select(:id)
    )

    collection = MapLocation.enriched_feature_collection(map_locations)
    features = collection[:features].filter_map { |feature| styled_feature(feature) }
    features += MasterportalPin.standalone_features_for_phase(@projekt_phase)

    { type: "FeatureCollection", features: features }
  end

  private

    # Pins set in /adm, through the API or by import carry no style of their own, and the
    # category of any pin can change later. So colour, icon and the filter follow the
    # category the pin has now; only pins without a category keep the style stored with them.
    def styled_feature(feature)
      properties = feature["properties"]
      pin_feature = properties["resource_type"] == RESOURCE_TYPE
      category = categories_by_pin_id[properties["id"]] if pin_feature

      if category
        return if @category_ids.any? && @category_ids.exclude?(category.id)

        properties = properties.merge(category_style(category))
      elsif @category_ids.any? && !stored_icon_selected?(properties)
        return
      end

      properties = properties.merge(rating_properties(properties["id"])) if pin_feature
      feature.merge("properties" => properties)
    end

    # The counts the badges on the pin show; nothing while ratings are off, and
    # no thumbs down while only thumbs up is offered.
    def rating_properties(pin_id)
      return {} unless @projekt_phase.ratings_enabled?

      up, down = rating_counts_by_pin_id[pin_id] || [0, 0]
      { "rating_up" => up, "rating_down" => (down unless @projekt_phase.ratings_up_only?) }.compact
    end

    def rating_counts_by_pin_id
      @rating_counts_by_pin_id ||= @projekt_phase.projekt_point_of_interest_pins
                                                 .pluck(:id, :cached_votes_up, :cached_votes_down)
                                                 .to_h { |id, up, down| [id, [up, down]] }
    end

    def category_style(category)
      style = {
        "feature_color" => category.color,
        "feature_icon_name" => category.icon,
        "feature_icon_unicode" => icon_unicodes[category.icon],
        "feature_category_name" => category.name
      }.compact

      style.merge("feature_icon_url" => category.icon_image_path)
    end

    def stored_icon_selected?(properties)
      icon = properties["feature_icon_name"] || properties["fa_icon_class"]
      icon.present? && icon.in?(selected_category_icons)
    end

    def categories_by_pin_id
      @categories_by_pin_id ||= @projekt_phase.projekt_point_of_interest_pins
                                              .includes(projekt_point_of_interest_category: { icon_image_attachment: :blob })
                                              .to_h { |pin| [pin.id, pin.projekt_point_of_interest_category] }
                                              .compact
    end

    def selected_category_icons
      @selected_category_icons ||= ProjektPointOfInterestCategory.where(id: @category_ids).pluck(:icon)
    end

    def icon_unicodes
      @icon_unicodes ||= AwesomeIcon.where(name: categories_by_pin_id.values.map(&:icon).uniq)
                                    .pluck(:name, :unicode).to_h
    end

    def empty_collection
      { type: "FeatureCollection", features: [] }
    end
end
