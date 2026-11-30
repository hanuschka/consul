require "base64"

# The look of the press graphics, taken from the project page: the primary
# colour (projekt.color, then the page's brand colour, then the instance's, as
# Mitmachbox::TafelDefaults#color), the header image of the project page and
# the instance's header logo, both as data URIs so the screenshot needs no
# session and no request.
class Press::Look
  HEX_COLOR = /\A#(\h{3}|\h{6})\z/
  FALLBACK_COLOR = "#004a83".freeze
  WHITE = "#ffffff".freeze
  DARK = "#1a1a1a".freeze
  BLACK = "#000000".freeze
  LOGO_NAME = Mitmachbox::TafelDefaults::LOGO_NAME

  # The header image only fills the band at the top: 2400 px are plenty for
  # the infographic at scale 2.
  # Transparent areas are flattened onto white, as JPEG has no alpha.
  HEADER_VARIANT = {
    resize_to_limit: [2400, 2400], background: "white", flatten: true, format: :jpg, saver: { quality: 82 }
  }.freeze
  # A logo larger than this is shrunk before it is inlined.
  LOGO_MAX_BYTES = 1.megabyte
  # An image that cannot be shrunk (SVG, some WebP) is only inlined up to
  # this size; a larger one is left out.
  INLINE_MAX_BYTES = 3.megabytes
  LOGO_VARIANT = { resize_to_limit: [800, 800], format: :png }.freeze
  IMAGE_TYPES = %w[image/png image/jpeg image/gif image/webp image/svg+xml].freeze

  def initialize(projekt)
    @projekt = projekt
  end

  # { "primary", "on_primary", "header_image", "logo" }
  def to_h
    {
      "primary" => primary,
      "on_primary" => on_primary,
      "header_image" => header_image,
      "logo" => logo
    }
  end

  # The shades the layout draws with, each derived from the primary colour:
  # light (waves), deep (the dark wave at the foot), the brand colour for
  # large text on white (contrast 3 : 1), the one for small text on white
  # (4.5 : 1), the swoosh on the primary ground and the text on the deep wave.
  # A light primary (yellow, light green) turns muddy when darkened, as the
  # platform's palette notes: its deep shade then goes almost to ink and the
  # brand text is ink, not a darkened primary.
  def palette
    @palette ||= begin
      light_primary = self.class.contrast(primary, WHITE) < 2
      light = self.class.mix(primary, WHITE, 0.84)
      deep = light_primary ? self.class.mix(primary, DARK, 0.9) : self.class.mix(primary, BLACK, 0.38)
      darker = light_primary ? [] : [deep, self.class.mix(primary, BLACK, 0.6)]
      {
        "primary" => primary,
        "on_primary" => on_primary,
        "light" => light,
        "deep" => deep,
        "on_deep" => self.class.contrast(WHITE, deep) >= 4.5 ? WHITE : DARK,
        "brand_text" => readable([primary, *darker], 3),
        "kicker" => readable([primary, *darker], 4.5),
        "dash" => self.class.contrast(primary, WHITE) >= 1.4 ? primary : deep,
        "accent_line" => distinct(light, primary) ? light : deep
      }
    end
  end

  def primary
    @primary ||= [@projekt.color, @projekt.page&.brand_color, Setting["brand_color"]]
      .filter_map { |value| normalize_hex(value) }
      .first || FALLBACK_COLOR
  end

  # Every text on the primary colour is large and bold, where 3 : 1 is enough:
  # white wherever it reaches that, else a near black.
  def on_primary
    self.class.contrast(WHITE, primary) >= 3 ? WHITE : DARK
  end

  def header_image
    return @header_image if defined?(@header_image)

    @header_image = load_header_image
  end

  def logo
    return @logo if defined?(@logo)

    @logo = load_logo
  end

  # WCAG contrast ratio of two #rrggbb colours.
  def self.contrast(first, second)
    one = luminance(first)
    two = luminance(second)
    lighter, darker = [one, two].minmax.reverse
    (lighter + 0.05) / (darker + 0.05)
  end

  def self.luminance(hex)
    channels(hex).map do |value|
      value /= 255.0
      value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
    end.zip([0.2126, 0.7152, 0.0722]).sum { |value, weight| value * weight }
  end

  # Per channel blend of `first` towards `second` by `share` (0..1).
  def self.mix(first, second, share)
    blended = channels(first).zip(channels(second)).map { |from, to| (from + ((to - from) * share)).round }
    "##{blended.map { |value| value.to_s(16).rjust(2, '0') }.join}"
  end

  def self.channels(hex)
    hex.delete_prefix("#").scan(/../).map { |pair| pair.to_i(16) }
  end

  private

    def normalize_hex(value)
      value = value.to_s.strip
      return unless value.match?(HEX_COLOR)

      hex = value.delete_prefix("#").downcase
      hex = hex.chars.map { |char| char * 2 }.join if hex.length == 3
      "##{hex}"
    end

    def readable(candidates, ratio)
      candidates.find { |color| self.class.contrast(color, WHITE) >= ratio } || DARK
    end

    # Whether two colours stand apart: a summed channel distance of 120 and more.
    def distinct(first, second)
      self.class.channels(first).zip(self.class.channels(second)).sum { |one, two| (one - two).abs } >= 120
    end

    def load_header_image
      image = @projekt.page&.image
      attachment = image&.attachment
      return unless attachment&.attached? && attachment.blob.present?

      blob = attachment.blob
      return unless blob.content_type.to_s.start_with?("image/")

      if blob.variable?
        variant = image.attachment_variant(**HEADER_VARIANT).processed
        data_uri(variant.download, "image/jpeg")
      elsif IMAGE_TYPES.include?(blob.content_type) && blob.byte_size <= INLINE_MAX_BYTES
        data_uri(blob.download, blob.content_type)
      end
    rescue StandardError => e
      Rails.logger.warn("[Press] Header image of projekt ##{@projekt.id} not inlined: #{e.class}")
      nil
    end

    def load_logo
      attachment = SiteCustomization::Image.find_by(name: LOGO_NAME)&.image
      return unless attachment&.attached?

      blob = attachment.blob
      return unless IMAGE_TYPES.include?(blob.content_type)

      if blob.byte_size > LOGO_MAX_BYTES && blob.variable?
        data_uri(attachment.variant(**LOGO_VARIANT).processed.download, "image/png")
      elsif blob.byte_size <= INLINE_MAX_BYTES
        data_uri(blob.download, blob.content_type)
      end
    rescue StandardError => e
      Rails.logger.warn("[Press] Logo not inlined: #{e.class}")
      nil
    end

    def data_uri(data, content_type)
      "data:#{content_type};base64,#{Base64.strict_encode64(data)}"
    end
end
