# The picture of the project's board for the citizen page, as one JPEG: the
# platform's preview cut at the trim (the print bleed off) and, for a foil
# project, the foil laid on the plate's exchange field.
#
# Kept under the board's state (Mitmachbox::PublicTafelService's version), so
# the platform draws a board once per change and not once per visitor.
class Mitmachbox::PublicTafelImage
  # The platform's preview is this wide; the close-up of the scene shows the
  # board at about this size.
  WIDTH = 1200
  QUALITY = 82
  CACHE_TTL = 1.day
  FAILURE_TTL = 1.minute
  # The production cache (memcached) takes values up to 1 MB.
  MAX_CACHED_BYTES = 900.kilobytes
  # The platform sends its previews as PNG. Anything else (an error page of a
  # proxy, for one) is not handed to ImageMagick, which would pick a reader
  # for it by its content.
  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b.freeze

  class NoPicture < Mitmachbox::Error; end

  # Whether the page should ask for a picture at all.
  def self.available_for?(projekt_phase)
    Mitmachbox.configured? && projekt_phase.remote_survey_created?
  end

  def self.call(tafel)
    new(tafel).call
  end

  def self.cache_key(tafel)
    "mitmachbox/public_tafel_image/#{tafel["project_id"]}/#{tafel["version"]}"
  end

  # tafel: the result of Mitmachbox::PublicTafelService.
  def initialize(tafel)
    @tafel = tafel
  end

  # JPEG bytes, or nil where the platform has no picture to give.
  def call
    return if @tafel.blank? || layers.empty?

    cached = Rails.cache.read(cache_key)
    return cached if cached.present?
    return if Rails.cache.read(failure_key)

    jpeg = compose
    Rails.cache.write(cache_key, jpeg, expires_in: CACHE_TTL) if jpeg.bytesize <= MAX_CACHED_BYTES
    jpeg
  rescue Mitmachbox::Error, MiniMagick::Error, MiniMagick::Invalid => e
    Rails.logger.warn(
      "[Mitmachbox] public board picture failed for project #{@tafel["project_id"]}: #{e.message}"
    )
    Rails.cache.write(failure_key, true, expires_in: FAILURE_TTL)
    nil
  end

  private

    def layers
      Array(@tafel["layers"])
    end

    def geometry
      @tafel["geometry"].to_h
    end

    def cache_key
      self.class.cache_key(@tafel)
    end

    def failure_key
      "#{cache_key}/failed"
    end

    def compose
      images = []
      board = trimmed(layers.first, images)
      board.resize("#{WIDTH}x>")

      if layers.size > 1
        foil = trimmed(layers.second, images)
        board = lay_on_field(board, foil)
        images << board
      end

      board.format("jpg") do |convert|
        convert.background("white")
        convert.alpha("remove")
        convert.strip
        convert.quality(QUALITY.to_s)
      end
      board.to_blob
    ensure
      images.each(&:destroy!)
    end

    # The layer's picture from the platform, cut at its trim.
    def trimmed(layer, images)
      png = download(layer["name"]).to_s.b
      raise NoPicture, "the #{layer["name"]} picture is no PNG" unless png.start_with?(PNG_SIGNATURE)

      image = MiniMagick::Image.read(png, ".png")
      images << image
      return image unless layer["bleed"]

      sheet = layer["name"] == "foil" ? geometry["field"] : geometry["trim"]
      bleed = geometry["bleed"].to_f
      left = (image.width * bleed / (sheet["w"] + (2 * bleed))).round
      top = (image.height * bleed / (sheet["h"] + (2 * bleed))).round

      image.combine_options do |convert|
        convert.crop("#{image.width - (2 * left)}x#{image.height - (2 * top)}+#{left}+#{top}")
        convert.repage.+
      end
      image
    end

    def lay_on_field(board, foil)
      scale = board.width / geometry.dig("trim", "w").to_f
      field = geometry["field"]

      foil.resize("#{(field["w"] * scale).round}x#{(field["h"] * scale).round}!")
      board.composite(foil) do |convert|
        convert.compose("Over")
        convert.geometry("+#{(field["x"] * scale).round}+#{(field["y"] * scale).round}")
      end
    end

    def download(name)
      case name
      when "plate" then client.dauertafel.plate_png
      when "foil" then client.projects.foil_png(@tafel["project_id"])
      else client.projects.tafel_png(@tafel["project_id"])
      end
    end

    def client
      @client ||= Mitmachbox::Client.new
    end
end
