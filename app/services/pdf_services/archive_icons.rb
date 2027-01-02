require "base64"

# The Font Awesome icons a document uses, as a small stylesheet with the fonts inside. The
# classes come from the editors' content (fas fa-check), the code of each icon from the gem
# the public pages take them from.
class PdfServices::ArchiveIcons
  FONTS = {
    "fas" => ["fa-solid-900.woff2", 900], "fa" => ["fa-solid-900.woff2", 900],
    "far" => ["fa-regular-400.woff2", 400], "fab" => ["fa-brands-400.woff2", 400]
  }.freeze
  ICON_CLASS = /\bfa-([a-z0-9-]+)\b/
  CODE = /^\$fa-var-([a-z0-9-]+):\s*\\([0-9a-f]+);/

  def self.stylesheet(html)
    names = html.scan(/class="([^"]*\bfa[srb]?\b[^"]*)"/).flatten
    return "" if names.empty?

    styles = FONTS.keys.select { |style| names.any? { |value| value.split.include?(style) } }
    icons = names.flat_map { |value| value.scan(ICON_CLASS).flatten }.uniq
    (styles.map { |style| font(style) } + icons.filter_map { |icon| rule(icon) }).join("\n")
  end

  def self.font(style)
    file, weight = FONTS.fetch(style)
    path = File.join(FontAwesome::Sass.fonts_path, "font-awesome", file)
    return "" unless File.exist?(path)

    data = Base64.strict_encode64(File.binread(path))
    "@font-face{font-family:\"Archive #{style}\";font-weight:#{weight};" \
      "src:url(\"data:font/woff2;base64,#{data}\") format(\"woff2\");}\n" \
      ".#{style}{font-family:\"Archive #{style}\";font-weight:#{weight};font-style:normal;" \
      "display:inline-block;line-height:1;}"
  end

  def self.rule(icon)
    code = codes[icon]
    ".fa-#{icon}::before{content:\"\\#{code}\";}" if code
  end

  def self.codes
    @codes ||= begin
      file = File.join(FontAwesome::Sass.stylesheets_path, "font-awesome", "_variables.scss")
      File.exist?(file) ? File.read(file).scan(CODE).to_h : {}
    end
  end

  private_class_method :font, :rule, :codes
end
