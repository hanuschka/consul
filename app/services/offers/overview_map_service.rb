class Offers::OverviewMapService
  # all_offers is the unfiltered list the visitor may see. The map belongs to the
  # page as long as any of those offers has a pin, so a filter or search without
  # matches empties the map instead of removing it.
  def initialize(filtered_scope, all_offers: filtered_scope)
    @filtered_scope = filtered_scope
    @all_offers = all_offers
  end

  def show?
    markers[:features].any? || any_pin?(@all_offers)
  end

  def markers
    @markers ||= {
      type: "FeatureCollection",
      features: pinned_offers.filter_map do |offer|
        pin = offer.map_location.pin_coordinates
        next if pin.blank?

        {
          type: "Feature",
          geometry: { type: "Point", coordinates: [pin[:longitude].to_f, pin[:latitude].to_f] },
          properties: {
            id: offer.id,
            title: offer.title,
            url: url_helpers.offer_path(offer),
            offer_types: offer.categories_of(:offer_type).map(&:name).select(&:present?),
            provider: offer.provider&.name.presence
          }.compact
        }
      end
    }
  end

  # The images of the offers on the map, for popups that show them.
  def images_by_offer_id
    offer_ids = markers[:features].map { |feature| feature[:properties][:id] }

    Image.where(imageable_type: "Offer", imageable_id: offer_ids)
         .includes(attachment_attachment: :blob)
         .select { |image| image.attachment.attached? }
         .index_by(&:imageable_id)
  end

  def bounds
    @bounds ||= if positions.uniq.size > 1
                  longitudes, latitudes = positions.transpose

                  { south: latitudes.min, west: longitudes.min, north: latitudes.max, east: longitudes.max }
                end
  end

  def center
    @center ||= if positions.uniq.one?
                  longitude, latitude = positions.first

                  { latitude: latitude, longitude: longitude }
                end
  end

  private

    def positions
      @positions ||= markers[:features].map { |feature| feature[:geometry][:coordinates] }
    end

    def pinned_offers
      Offer.where(id: @filtered_scope.unscope(:select, :order).select(:id))
           .joins(:map_location)
           .includes(:map_location, :translations, :provider, categories: :translations)
    end

    def any_pin?(scope)
      MapLocation.where(mappable_type: "Offer", mappable_id: scope.unscope(:select, :order).select(:id))
                 .any? { |map_location| map_location.pin_coordinates.present? }
    end

    def url_helpers
      Rails.application.routes.url_helpers
    end
end
