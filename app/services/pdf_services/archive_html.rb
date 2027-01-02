# Turns the HTML of a content block or a phase text into what the archive PDF prints: everything
# a visitor can open by a click is open (accordions, tabs, sliders), everything that only works
# on a screen (maps, videos, embedded pages, form fields) becomes a note with its address, and
# every image of this instance is part of the document.
class PdfServices::ArchiveHtml
  MAP_TOKEN = "{{projekt_map}}".freeze
  MAPS = "[data-archive-map], .js-projekt-map-embed, [data-map], .js-projekt-map, .map_location".freeze
  EMBEDS = "iframe, oembed, embed, object".freeze
  VIDEO_HOSTS = /(\A|\.)(youtube\.com|youtube-nocookie\.com|youtu\.be|vimeo\.com|peertube\.[a-z.]+)\z/i

  # What only controls the page on a screen or repeats an image that is printed anyway.
  SCREEN_ONLY = %w[
    input textarea select script style
    .orbit-controls .orbit-bullets .js-slider-thumbs-sync-thumbs .show-for-sr .image-maximize-button
  ].join(", ").freeze
  ZOOM_ICONS = ".fa-search-plus, .fa-magnifying-glass-plus".freeze

  # Collapsed on the page until a visitor opens them.
  EXPANDABLE = %w[
    accordion-content mj_accordion_content tabs-panel orbit-slide reveal dropdown-pane is-accordion-submenu
  ].freeze
  # A control names the element it opens in one of these attributes.
  CONTROL_TARGETS = %w[data-toggle data-open aria-controls data-target].freeze
  HIDING_CLASSES = %w[hide is-hidden hidden].freeze

  # Sized for one slide at a time; on paper all of them stand below each other.
  SLIDERS = ".orbit, .orbit-wrapper, .orbit-container".freeze

  # Cuts text off on paper: a fixed height, a scroll area, a clamp, a fixed position.
  CUTTING_PROPERTIES = /\A(max-height|overflow(-[xy])?|-webkit-line-clamp|line-clamp|text-overflow
                          |animation.*|transition.*|content-visibility|scroll-.*)\z/x
  VIEWPORT_UNIT = /\d(vh|dvh|svh|lvh)\b/i

  def self.call(html, images:, page_url:)
    new(html, images: images, page_url: page_url).call
  end

  def initialize(html, images:, page_url:)
    @html = html.to_s
    @images = images
    @page_url = page_url
  end

  def call
    return "".html_safe if @html.blank?

    @doc = Nokogiri::HTML::DocumentFragment.parse(prepared_html)
    remove_screen_only_parts
    name_tab_panels
    open_collapsed_parts
    replace_maps
    replace_embeds
    clean_styles
    inline_images
    clean_links
    unwrap_form_parts

    @doc.to_html.html_safe
  end

  private

    def prepared_html
      html = @html.match?(/<[a-z]/i) ? @html : helpers.simple_format(ERB::Util.html_escape(@html))
      html = AdminWYSIWYGSanitizer.new.sanitize(html).to_s
      html = ContentBlocks::ImageCredits.apply(html) do |credits|
        helpers.tag.span(credits, class: "archive-credit")
      end

      html.gsub(MAP_TOKEN) { %(<div data-archive-map="true"></div>) }
    end

    def remove_screen_only_parts
      @doc.css(SCREEN_ONLY).each(&:remove)
      @doc.css(ZOOM_ICONS).each do |icon|
        holder = icon.parent
        alone = holder&.element? && holder.name == "span" && holder.text.blank? && holder.element_children.one?
        alone ? holder.remove : icon.remove
      end
    end

    # The bar of a tab group is a row of controls: each title moves above its own panel.
    def name_tab_panels
      @doc.css(".tabs, [data-tabs]").each do |bar|
        bar.css("a[href^='#'], [aria-controls]").each do |control|
          target = element_by_id(control["href"].to_s.delete_prefix("#").presence || control["aria-controls"])
          next if target.nil? || control.text.blank?

          expand(target)
          target.prepend_child(element("p", control.text.squish, class: "archive-tab-title"))
        end

        bar.remove
      end
    end

    def open_collapsed_parts
      EXPANDABLE.each { |name| @doc.css(".#{name}").each { |node| expand(node) } }

      CONTROL_TARGETS.each do |attribute|
        @doc.css("[#{attribute}]").each { |control| expand(element_by_id(control[attribute])) }
      end
    end

    def expand(node)
      return if node.nil?

      classes = node["class"].to_s.split - HIDING_CLASSES
      node["class"] = (classes | ["archive-expanded"]).join(" ")
      node["style"] = declarations(node).reject { |name, value| name == "display" && value.match?(/none/i) }
                                        .map { |pair| pair.join(": ") }.join("; ")
    end

    def replace_maps
      maps = @doc.css(MAPS).to_a
      maps.each do |map|
        next if map.ancestors.any? { |ancestor| maps.include?(ancestor) }

        map.replace(note(:map, @page_url))
      end
    end

    def replace_embeds
      @doc.css(EMBEDS).each do |embed|
        address = absolute(embed["src"].presence || embed["data-src"].presence ||
                           embed["url"].presence || embed["data"])
        kind = video?(address) ? :video : :embed
        figure = embed.parent if embed.parent&.name == "figure"

        (figure || embed).replace(note(kind, watch_page(address) || @page_url, title: embed["title"].presence))
      end
    end

    def clean_styles
      sliders = @doc.css(SLIDERS).to_a
      @doc.css("[style]").each do |node|
        rules = declarations(node)
        mark_scroll_row(node, rules)
        kept = rules.filter_map { |name, value| printable_rule(node, name, value) }
        kept.reject! { |rule| rule.start_with?("min-height", "background") } if sliders.include?(node)
        kept.any? ? node["style"] = kept.join("; ") : node.delete("style")
      end
    end

    # Cards that scroll sideways on the page stand below each other in rows on paper.
    def mark_scroll_row(node, rules)
      scrolls = rules.any? { |name, value| name.start_with?("overflow") && value.match?(/auto|scroll/i) }
      flex = rules.any? { |name, value| name == "display" && value.match?(/flex|grid/i) }
      return unless scrolls && flex

      node["class"] = [node["class"], "archive-row"].compact_blank.join(" ")
    end

    def printable_rule(node, name, value)
      return if name.match?(CUTTING_PROPERTIES) || value.match?(VIEWPORT_UNIT) || value.match?(/url\s*\(/i)
      return if name == "position" && value.match?(/fixed|sticky/i)
      return if name == "opacity" && value.to_f.zero?

      name = "min-height" if name == "height" && value.match?(/\d(px|rem|em)/i) && %w[img svg].exclude?(node.name)

      "#{name}: #{value}"
    end

    def inline_images
      @doc.css("source").each(&:remove)
      @doc.css("img").each do |image|
        uri = @images.data_uri(image["src"])
        next image.replace(missing_image(image)) if uri.nil?

        image["src"] = uri
        image["alt"] ||= ""
        %w[srcset sizes loading data-full-image-url].each { |attribute| image.delete(attribute) }
      end
    end

    def missing_image(image)
      address = absolute(image["src"])
      return element("span", "", class: "archive-missing") if address.nil?

      note(:image, address, title: image["alt"].presence)
    end

    # A link leads somewhere outside the document or nowhere: what only moved the page or
    # opened an image in large loses its address, a path of this instance gets its full one.
    def clean_links
      @doc.css("a").each do |link|
        next if link["class"].to_s.include?("archive-note")

        address = link["href"].to_s.strip
        screen_only = address.start_with?("#") || link["class"].to_s.split.include?("glightbox")
        target = screen_only ? nil : absolute(address)
        target.nil? ? link.delete("href") : link["href"] = target
      end
    end

    def unwrap_form_parts
      @doc.css("button").each do |button|
        button.name = "span"
      end
      @doc.css("form, label").each { |node| node.replace(node.children) }
    end

    def note(kind, address, title: nil)
      box = element("div", nil, class: "archive-note")
      label = I18n.t("adm.projekts.projekts.archive.notes.#{kind}")
      box.add_child(element("strong", title ? "#{label}: #{title}" : label))
      box.add_child(element("a", address, href: address)) if address.present?
      box
    end

    def element(name, text, **attributes)
      node = Nokogiri::XML::Node.new(name, @doc.document)
      node.content = text if text
      attributes.each { |key, value| node[key.to_s] = value }
      node
    end

    def element_by_id(id)
      return if id.blank?

      @doc.css("[id]").find { |node| node["id"] == id }
    end

    # A declaration without its value (or a stray fragment) is dropped. No data URI is split:
    # the sanitizer keeps no url() in a style.
    def declarations(node)
      node["style"].to_s.split(";").filter_map do |rule|
        name, value = rule.split(":", 2).map { |part| part.to_s.strip }
        [name.downcase, value] if name.present? && value.present?
      end
    end

    # The address of a player only works inside a page; the document links the video itself.
    def watch_page(address)
      address.to_s
             .sub(%r{\Ahttps?://(?:www\.)?youtube(?:-nocookie)?\.com/embed/([\w-]+).*\z}i, 'https://www.youtube.com/watch?v=\1')
             .sub(%r{\Ahttps?://player\.vimeo\.com/video/(\d+).*\z}i, 'https://vimeo.com/\1')
             .presence
    end

    def video?(address)
      URI.parse(address.to_s).host.to_s.match?(VIDEO_HOSTS)
    rescue URI::InvalidURIError
      false
    end

    def absolute(address)
      address = address.to_s.strip
      return if address.blank? || address.match?(/\A(javascript|data|blob):/i)
      return "https:#{address}" if address.start_with?("//")
      return address if address.match?(/\A[a-z][a-z0-9+.-]*:/i)

      URI.join(@page_url, address).to_s
    rescue URI::Error
      nil
    end

    def helpers
      ActionController::Base.helpers
    end
end
