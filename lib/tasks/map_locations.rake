namespace :map_locations do
  desc "Queues the map crop of the cards for places that have none yet"
  task card_images: :environment do
    # One crop every few seconds, so the tile server is not asked for
    # everything at once.
    pause = ENV.fetch("PAUSE", 3).to_i.seconds
    queued = 0

    MapLocation.missing_card_image.find_each do |map_location|
      MapLocations::CardImageJob.set(wait: queued * pause).perform_later(map_location.id)
      queued += 1
    end

    puts "#{queued} map crops queued"
  end
end
