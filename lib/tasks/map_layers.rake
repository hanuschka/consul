namespace :map_layers do
  desc "Changes layers that show the regular OpenStreetMap picture to the standard map picture"
  task standard_tiles: :environment do
    changed = MapLayer.change_regular_osm_to_standard_tiles

    puts "#{changed} map layers changed to the standard map picture"
  end
end
