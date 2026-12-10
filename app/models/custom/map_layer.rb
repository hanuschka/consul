load Rails.root.join("app", "models", "map_layer.rb")

class MapLayer < ApplicationRecord
  # The map picture of every map without a base layer of its own, and the one to fall
  # back on when its server does not deliver. App.MapTiles (config/map_tiles.js) names
  # the same two for the maps in the browser: keep both in step.
  STANDARD_TILES = {
    provider: "https://{s}.tile.openstreetmap.fr/hot/{z}/{x}/{y}.png",
    attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors, ' \
                 'Tiles: <a href="https://www.hotosm.org/" title="Humanitarian OpenStreetMap Team">' \
                 "Humanitarian OSM Team</a>, " \
                 'hosted by <a href="https://openstreetmap.fr/" title="OpenStreetMap France">OSM France</a>'
  }.freeze
  FALLBACK_TILES = {
    provider: "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
    attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
  }.freeze

  # The ways the regular OpenStreetMap picture has been entered as a layer: with or
  # without protocol and subdomain.
  REGULAR_OSM_PROVIDER = %r{\A(https?:)?//(\{s\}\.)?tile\.openstreetmap\.org/\{z\}/\{x\}/\{y\}\.png\z}

  # Only configuration API writes: projekt creation copies every default layer.
  audited if: ->(_map_layer) { Current.api_client.present? }

  def self.with_regular_osm_tiles
    regular.select { |map_layer| map_layer.provider.to_s.strip.match?(REGULAR_OSM_PROVIDER) }
  end

  # Layers that were set up with the regular OpenStreetMap picture, the standard until
  # now, show the standard picture of today. Layers of any other server stay as they
  # are. Returns how many were changed.
  def self.change_regular_osm_to_standard_tiles
    with_regular_osm_tiles.count { |map_layer| map_layer.update(STANDARD_TILES) }
  end

  def standard_tiles?
    regular? && provider.to_s == STANDARD_TILES[:provider]
  end
end
