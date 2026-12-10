require "faraday"

# The crop of the map a card shows for a contribution without a photo: the tiles
# of the base layer around the place, put together into one image when the place
# is saved; on a Mapbox map one picture of the crop in the style of the map. The
# form preview draws the same crop in the browser (user_resources_sheet_form.js):
# size, zoom and centre have to stay in step.
class MapLocations::CardImageService < ApplicationService
  WIDTH = 590
  HEIGHT = 355
  ZOOM = 16
  TILE_SIZE = 256
  # Mapbox counts its zoom in tiles of 512 pixels: one level less shows the same
  # piece of the world.
  MAPBOX_ZOOM = ZOOM - 1
  MAPBOX_STYLE = %r{\Amapbox://styles/([\w.-]+/[\w.-]+)\z}
  MAPBOX_ATTRIBUTION = '&copy; <a href="https://www.mapbox.com/about/maps/">Mapbox</a> ' \
                       '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'.freeze
  EARTH_CIRCUMFERENCE = 2 * Math::PI * 6_378_137
  MAX_LATITUDE = 85.0511
  BACKGROUND = "#e9ecef".freeze
  SUBDOMAINS = %w[a b c].freeze
  ALLOWED_CONTENT_TYPES = %w[image/png image/jpeg image/webp].freeze
  MAX_PART_BYTE_SIZE = 2.megabytes
  CONNECT_TIMEOUT = 5
  READ_TIMEOUT = 10

  def initialize(map_location:)
    @map_location = map_location
    @tempfiles = []
  end

  def call
    image = build_image

    if image.present?
      attach(image)
    elsif @map_location.card_image.attached?
      @map_location.card_image.purge
    end

    image.present?
  ensure
    @tempfiles.each(&:close!)
  end

  private

    def build_image
      return if center.blank?

      sources.each_with_index do |source, index|
        loaded = load(source[:parts])
        next if loaded.nil?

        report_fallback if index.positive?
        @attribution = source[:attribution]
        @attribution_html = source[:attribution_html]

        return compose(loaded)
      end

      Sentry.capture_exception(@download_error) if @download_error && defined?(Sentry)

      nil
    rescue MiniMagick::Error, URI::InvalidURIError => e
      Sentry.capture_exception(e) if defined?(Sentry)

      nil
    end

    # All parts of one source, or nothing: a crop with holes is no crop.
    def load(parts)
      loaded = []

      parts.each do |part|
        file = download(part[:url])
        return nil if file.nil?

        loaded << part.merge(file: file)
      end

      loaded.presence
    rescue Faraday::Error => e
      @download_error = e

      nil
    end

    # Tells us that the first server asked for the map picture did not deliver.
    def report_fallback
      return if !defined?(Sentry)

      Sentry.capture_message("Map tiles: the standard server did not deliver, card image drawn from the fallback")
    end

    # The middle of everything the citizen drew; a single pin is its own middle.
    def center
      @center ||= begin
        drawn = @map_location.to_geo_json["features"].flat_map do |feature|
          points(feature.dig("geometry", "coordinates"))
        end

        if drawn.any?
          longitudes, latitudes = drawn.transpose

          { longitude: longitudes.minmax.sum / 2.0, latitude: latitudes.minmax.sum / 2.0 }
        end
      end
    end

    def points(coordinates)
      return [] if !coordinates.is_a?(Array)
      return [coordinates.first(2).map(&:to_f)] if coordinates.first.is_a?(Numeric)

      coordinates.flat_map { |nested| points(nested) }
    end

    # Where the crop can come from, in the order it is tried, each with its parts
    # (the tiles of a regular layer, or one picture of the whole crop from a WMS)
    # and the credit it needs. Only the standard map picture has a fallback: what a
    # project has set up for itself is not replaced by another map.
    def sources
      return mapbox_sources if @map_location.mapbox?
      return [] if !@map_location.leaflet?

      if base_layer.nil?
        [tile_source(MapLayer::STANDARD_TILES), tile_source(MapLayer::FALLBACK_TILES)]
      elsif base_layer.wms?
        [source(wms_parts(base_layer), base_layer.attribution)]
      elsif base_layer.standard_tiles?
        [tile_source(provider: base_layer.provider, attribution: base_layer.attribution),
         tile_source(MapLayer::FALLBACK_TILES)]
      elsif base_layer.regular?
        [tile_source(provider: base_layer.provider.to_s, attribution: base_layer.attribution)]
      else
        []
      end
    end

    def tile_source(tiles)
      source(tile_parts(tiles[:provider]), tiles[:attribution])
    end

    # A Mapbox map is drawn from a style, not from tiles: Mapbox hands out one
    # picture of the whole crop in that style. Where it does not, or where the
    # instance has no style or key, the standard map picture stands in.
    def mapbox_sources
      [
        (source(mapbox_parts, MAPBOX_ATTRIBUTION) if mapbox_parts.any?),
        tile_source(MapLayer::STANDARD_TILES),
        tile_source(MapLayer::FALLBACK_TILES)
      ].compact
    end

    # The credit moves from the picture into the line of the card; the mark of
    # Mapbox stays on the picture.
    def mapbox_parts
      @mapbox_parts ||= begin
        style = mapbox_style.to_s[MAPBOX_STYLE, 1]
        token = ExternalApiKey.mapbox_public_token

        if style.present? && token.present?
          place = format("%<longitude>s,%<latitude>s", longitude: center[:longitude].round(6),
                                                        latitude: center[:latitude].round(6))
          url = "https://api.mapbox.com/styles/v1/#{style}/static/#{place},#{MAPBOX_ZOOM},0,0/" \
                "#{WIDTH}x#{HEIGHT}?#{{ access_token: token, attribution: false }.to_query}"

          [{ url: url, left: 0, top: 0, width: WIDTH, height: HEIGHT }]
        else
          []
        end
      end
    end

    # The style of the map the entry is shown on, as Shared::MapComponent picks
    # it: the one set on a map, else the one of the instance.
    def mapbox_style
      maps = [@map_location, @map_location.mappable.try(:projekt_phase)&.map_location,
              MapLocation.find_by(default: true)]

      maps.compact.filter_map { |map| map.mapbox_style_id.presence }.first ||
        Rails.application.secrets.dig(:mapbox, :style_id)
    end

    def source(parts, attribution)
      { parts: parts, attribution: credit(attribution), attribution_html: credit_html(attribution) }
    end

    # The layer the map of the entry opens with: Shared::MapComponent#layers
    # hands the same list to the map script, which shows its first base layer.
    # Ideas and deficiency reports hang off no phase and take the default.
    def base_layer
      return @base_layer if defined?(@base_layer)

      mappable = @map_location.mappable
      layers = mappable.try(:inherited_map_layers) ||
               mappable.try(:projekt_phase)&.map_layers ||
               mappable.try(:projekt)&.map_layers ||
               MapLayer.default

      @base_layer = layers.to_a.sort_by(&:id).find(&:base?)
    end

    def world_size
      TILE_SIZE * (2**ZOOM)
    end

    # Top left corner of the crop in the pixels of the whole world at ZOOM.
    def origin
      @origin ||= begin
        sine = Math.sin(center[:latitude].clamp(-MAX_LATITUDE, MAX_LATITUDE) * Math::PI / 180)
        x = (center[:longitude] + 180.0) / 360.0 * world_size
        y = (0.5 - (Math.log((1 + sine) / (1 - sine)) / (4 * Math::PI))) * world_size

        [(x - (WIDTH / 2.0)).round, (y - (HEIGHT / 2.0)).round]
      end
    end

    def tile_parts(template)
      left, top = origin
      columns = (left / TILE_SIZE)..((left + WIDTH - 1) / TILE_SIZE)
      rows = (top / TILE_SIZE)..((top + HEIGHT - 1) / TILE_SIZE)

      tiles = columns.to_a.product(rows.to_a).map do |column, row|
        {
          url: tile_url(template, column, row),
          left: (column * TILE_SIZE) - left,
          top: (row * TILE_SIZE) - top,
          width: TILE_SIZE,
          height: TILE_SIZE
        }
      end

      tiles.any? { |tile| tile[:url].include?("{") } ? [] : tiles
    end

    def tile_url(template, column, row)
      template
        .gsub("{s}", SUBDOMAINS[(column + row).abs % SUBDOMAINS.size])
        .gsub("{z}", ZOOM.to_s)
        .gsub("{x}", column.to_s)
        .gsub("{y}", row.to_s)
        .gsub("{r}", "")
    end

    def wms_parts(layer)
      left, top = origin
      west, north = mercator(left, top)
      east, south = mercator(left + WIDTH, top + HEIGHT)
      query = {
        service: "WMS",
        request: "GetMap",
        version: "1.1.1",
        layers: layer.layer_names.to_s,
        styles: "",
        format: layer.transparent? ? "image/png" : "image/jpeg",
        transparent: layer.transparent?,
        srs: "EPSG:3857",
        width: WIDTH,
        height: HEIGHT,
        bbox: [west, south, east, north].join(",")
      }
      separator = layer.provider.to_s.include?("?") ? "&" : "?"
      url = "#{layer.provider}#{separator}#{query.to_query}"

      [{ url: url, left: 0, top: 0, width: WIDTH, height: HEIGHT }]
    end

    def mercator(x, y)
      [
        ((x.to_f / world_size) - 0.5) * EARTH_CIRCUMFERENCE,
        (0.5 - (y.to_f / world_size)) * EARTH_CIRCUMFERENCE
      ]
    end

    def download(url)
      return if !%w[http https].include?(URI.parse(url).scheme)

      response = connection.get(url)
      return if !response.success?

      content_type = response.headers["content-type"].to_s.split(";").first.to_s.strip
      data = response.body.to_s
      return if ALLOWED_CONTENT_TYPES.exclude?(content_type) || data.bytesize > MAX_PART_BYTE_SIZE

      tempfile("part").tap do |file|
        file.write(data)
        file.flush
      end
    end

    def compose(loaded)
      output = tempfile(["map-card", ".jpg"])

      MiniMagick::Tool::Convert.new do |convert|
        convert.size "#{WIDTH}x#{HEIGHT}"
        convert << "xc:#{BACKGROUND}"

        loaded.each do |part|
          convert.stack do |stack|
            stack << part[:file].path
            stack.resize "#{part[:width]}x#{part[:height]}!"
          end
          convert.geometry format("%+d%+d", part[:left], part[:top])
          convert.composite
        end

        convert.quality 82
        convert << output.path
      end

      output
    end

    def attach(image)
      # Attaching saves the place. It has not moved, so its address and district
      # are not looked up again.
      @map_location.skip_masterportal_geocoding = true

      File.open(image.path, "rb") do |io|
        @map_location.card_image.attach(
          io: io,
          filename: "map-card-#{@map_location.id}.jpg",
          content_type: "image/jpeg",
          metadata: { attribution: @attribution, attribution_html: @attribution_html }
        )
      end
    end

    # The tile provider has to be named wherever its map is shown: its credit line
    # as plain text.
    def credit(attribution)
      text = ActionController::Base.helpers.strip_tags(attribution.to_s)

      CGI.unescapeHTML(text).squish.presence
    end

    # The same line with its links and nothing else, for the credit below a list
    # of cards.
    def credit_html(attribution)
      html = Rails::Html::SafeListSanitizer.new.sanitize(attribution.to_s, tags: %w[a], attributes: %w[href title])

      html.to_s.squish.presence
    end

    def tempfile(name)
      Tempfile.new(name, binmode: true).tap { |file| @tempfiles << file }
    end

    def connection
      @connection ||= Faraday.new(headers: { "User-Agent" => user_agent }) do |faraday|
        faraday.options.timeout = READ_TIMEOUT
        faraday.options.open_timeout = CONNECT_TIMEOUT
        faraday.adapter Faraday.default_adapter
      end
    end

    # Tile providers ask for a client they can tell apart.
    def user_agent
      ["Consul", Rails.application.secrets.server_name.presence].compact.join(" ")
    end
end
