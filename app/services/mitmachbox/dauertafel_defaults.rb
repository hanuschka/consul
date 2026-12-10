# What the design form of the organisation's Dauertafel shows on the instance
# page before there is one: the first plate style the platform offers, the
# instance colour and the organisation's name as Kopfzeile. Nothing is sent:
# the admin saves the form. The colour is the instance part of
# Mitmachbox::TafelDefaults' chain (Setting["brand_color"]); the logo is not
# uploaded, the admin adds it as a picture.
#
# `options` is the platform's GET /dauertafel/options (style_directions,
# limits), read tolerantly: without it there is no template and the Kopfzeile
# is cut to the platform's own limit.
class Mitmachbox::DauertafelDefaults
  # Dauertafel::CONTENT_LIMITS["kopfzeile"] on the platform.
  FALLBACK_KOPFZEILE_LIMIT = 40

  def initialize(options: nil)
    @options = options.is_a?(Hash) ? options : {}
  end

  # { "design" => { "template" }, "brand_colors" => { "primary" },
  #   "content" => { "kopfzeile" } }, each part only when there is a value.
  # brand_colors has the shape the platform's PUT takes.
  def call
    defaults = {}
    defaults["design"] = { "template" => template } if template
    defaults["brand_colors"] = { "primary" => color } if color
    defaults["content"] = { "kopfzeile" => kopfzeile } if kopfzeile.present?
    defaults
  end

  private

    def template
      first = Array.wrap(@options["style_directions"]).find { |direction| direction.is_a?(Hash) }
      key = first && first["key"]

      key if key.is_a?(String) && key.present?
    end

    # #rrggbb in lower case, as Mitmachbox::TafelDefaults writes it.
    def color
      value = Setting["brand_color"].to_s.strip
      return unless value.match?(Mitmachbox::TafelDefaults::HEX_COLOR)

      hex = value.delete_prefix("#").downcase
      hex = hex.chars.map { |char| char * 2 }.join if hex.length == 3

      "##{hex}"
    end

    def kopfzeile
      Mitmachbox::WordCut.call(Setting["org_name"], kopfzeile_limit)
    end

    def kopfzeile_limit
      limits = @options["limits"]
      limit = limits.is_a?(Hash) ? limits["kopfzeile"] : nil

      limit.is_a?(Integer) && limit.positive? ? limit : FALLBACK_KOPFZEILE_LIMIT
    end
end
