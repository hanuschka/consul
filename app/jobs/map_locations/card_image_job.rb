class MapLocations::CardImageJob < ApplicationJob
  queue_as :default

  def perform(map_location_id)
    map_location = MapLocation.find_by(id: map_location_id)
    return if map_location.blank?

    MapLocations::CardImageService.call(map_location: map_location)
  end
end
