# Shows the credit an editor stored with an admin image (Dateien, Admin-Bilder) on every
# content block image that displays this file.
#
# The credit lives on the image only. A content block body never contains it: the label is
# added when the block is rendered and removed again before a block is saved. Changing or
# removing the credit therefore changes every page that uses the image.
#
# A body stores nothing but the image address, in one of two forms: the blob key
# (/blobs/<key>/variant) or a signed blob id (/rails/active_storage/representations/...).
# Both are read from the markup, the signed id is decoded without a query, and all credits
# of one body are loaded with a single query.
class ContentBlocks::ImageCredits
  WRAPPER_CLASS = "content-block-image-credit".freeze
  LABEL_CLASS = "image-credit-label".freeze

  SIGNED_BLOB_ID = %r{/rails/active_storage/(?:representations|blobs)/(?:redirect/|proxy/)?([^/?#]+)}
  BLOB_KEY = %r{/blobs/([^/?#]+)}

  # Logos, pictograms and icons get no label: it would cover most of the image.
  MIN_DISPLAYED_SIZE = 150
  MIN_ORIGINAL_WIDTH = 200

  PIXEL_SIZE = /(?:\A|;)\s*(?:max-)?(?:width|height)\s*:\s*(\d+(?:\.\d+)?)px/i
  PERCENT_WIDTH = /(?:\A|;)\s*width\s*:\s*(\d+(?:\.\d+)?%)/i
  PERCENT_HEIGHT = /(?:\A|;)\s*height\s*:\s*(\d+(?:\.\d+)?%)/i
  FLOAT = /(?:\A|;)\s*float\s*:\s*(left|right)/i
  DISPLAY_BLOCK = /(?:\A|;)\s*display\s*:\s*block/i
  MARGIN = /
    (?:\A|;)\s*(margin(?:-(?:top|right|bottom|left))?)\s*:
    \s*([\w\s.%+-]+?)\s*(?:!important\s*)?(?=;|\z)
  /ix

  # Yields the credit of each labelled image and expects the label markup back, so the
  # caller decides how a label looks (Shared::ImageCreditComponent).
  def self.apply(html, &label)
    new(html).apply(&label)
  end

  def self.strip(html)
    new(html).strip
  end

  def initialize(html)
    @html = html
  end

  def apply
    return html if html.blank? || html.exclude?("<img")

    doc = parse
    unwrap(doc)

    references = doc.css("img").filter_map do |img|
      reference = reference_of(img)

      [img, reference] if reference
    end

    credits = credits_for(references.map(&:last))
    return html if credits.empty?

    labelled = false

    references.each do |img, reference|
      credit = credits[reference]
      next if credit.blank? || too_small?(img, credit[:original_width])

      wrap(img, yield(credit[:credits]).to_s)
      labelled = true
    end

    labelled ? doc.to_html : html
  end

  def strip
    return html if html.blank? || html.exclude?(WRAPPER_CLASS)

    doc = parse
    unwrap(doc)
    doc.to_html
  end

  private

    attr_reader :html

    def parse
      Nokogiri::HTML::DocumentFragment.parse(html)
    end

    def unwrap(doc)
      doc.css("span.#{WRAPPER_CLASS}").each do |wrapper|
        wrapper.element_children.each do |child|
          child.remove if child["class"].to_s.split.include?(LABEL_CLASS)
        end

        wrapper.replace(wrapper.children)
      end
    end

    def reference_of(img)
      [img["src"], img["data-full-image-url"]].each do |url|
        next if url.blank?

        if url.include?("/rails/active_storage/")
          blob_id = blob_id_of(url[SIGNED_BLOB_ID, 1])

          return [:id, blob_id] if blob_id
        elsif (key = url[BLOB_KEY, 1])
          return [:key, key]
        end
      end

      nil
    end

    def blob_id_of(signed_id)
      return nil if signed_id.blank?

      ActiveStorage.verifier.verified(CGI.unescape(signed_id), purpose: :blob_id)
    end

    def credits_for(references)
      keys = references.filter_map { |kind, value| value if kind == :key }.uniq
      ids = references.filter_map { |kind, value| value if kind == :id }.uniq
      return {} if keys.empty? && ids.empty?

      blobs = ActiveStorage::Blob.arel_table

      AdminImage
        .joins(storage_data_attachment: :blob)
        .where.not(credits: [nil, ""])
        .where(blobs[:key].in(keys).or(blobs[:id].in(ids)))
        .pluck(blobs[:key], blobs[:id], :credits, :width, blobs[:metadata])
        .each_with_object({}) do |(key, id, credits, width, metadata), result|
          credit = { credits: credits, original_width: width.presence || metadata_width(metadata) }

          result[[:key, key]] = credit
          result[[:id, id]] = credit
        end
    end

    def metadata_width(metadata)
      metadata = JSON.parse(metadata) if metadata.is_a?(String)

      metadata.is_a?(Hash) ? metadata["width"] : nil
    rescue JSON::ParserError
      nil
    end

    def too_small?(img, original_width)
      return true if original_width.present? && original_width.to_i < MIN_ORIGINAL_WIDTH

      sizes = img["style"].to_s.scan(PIXEL_SIZE).flatten
      sizes += [img["width"], img["height"]].select { |value| value.to_s.match?(/\A\d+\z/) }

      sizes.any? { |size| size.to_f < MIN_DISPLAYED_SIZE }
    end

    def wrap(img, label)
      # Not the parent: the parser nests the image in the <source> before it.
      target = img.ancestors("picture").first || img
      layout = layout_of(img)

      wrapper = Nokogiri::XML::Node.new("span", img.document)
      wrapper["class"] = [WRAPPER_CLASS, *layout[:modifiers]].join(" ")
      wrapper["style"] = layout[:style] if layout[:style].present?

      target.replace(wrapper)
      wrapper.add_child(target)
      wrapper.add_child(label)
    end

    # The wrapper takes the place of the image in the layout of the block, so it has to
    # take over what positioned the image: a width or height in percent, a float, a block
    # display and its margins. The matching rules are in image_credit.scss. The style of
    # the image itself stays as it is stored.
    def layout_of(img)
      style = img["style"].to_s
      in_figure = img.parent&.name == "figure"
      modifiers = []
      declarations = []

      if (width = style[PERCENT_WIDTH, 1])
        modifiers << "-fluid-width"
        declarations << "width:#{width}"
      end

      if (height = style[PERCENT_HEIGHT, 1])
        modifiers << "-fluid-height"
        declarations << "height:#{height}"
      end

      if (float = style[FLOAT, 1])
        modifiers << "-float"
        declarations << "float:#{float.downcase}"
      end

      if in_figure || width || style.match?(DISPLAY_BLOCK)
        modifiers << "-block"
        modifiers << "-fit" if !in_figure && !width
      end

      margins = style.scan(MARGIN).map { |property, value| "#{property.downcase}:#{value}" }

      if margins.any?
        modifiers << "-margin"
        declarations.concat(margins)
      end

      { modifiers: modifiers, style: declarations.join(";") }
    end
end
