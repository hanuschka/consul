# Pre-fills the platform's project board the first time an admin opens the
# board tab: colour, texts, logo and header image of the Consul project page.
# Runs only on a board without any text that is still designed on the platform,
# so a second admin, a board with platform content or an uploaded PDF is never
# overwritten. Two updates, in this order: first the look (template, colour,
# logo), then the texts, cut to the limits of the template the platform answers
# with. A run that failed between the two starts again on the next open, so
# assets the board already holds are reused instead of uploaded twice.
class Mitmachbox::TafelDefaults
  STYLE_DIRECTION = "klar".freeze
  ONLINE_HINWEIS = "Sie können auch online mitmachen.".freeze
  LOGO_NAME = "logo_header".freeze

  # Platform caps (TafelContent::LIMITS), used when the project carries none.
  FALLBACK_LIMITS = {
    "platform_header" => 40, "headline" => 60, "thema" => 320, "online_hinweis" => 180, "printed_url" => 60
  }.freeze

  TEXT_KEYS = %w[platform_header headline thema online_hinweis printed_url].freeze
  HEX_COLOR = /\A#(\h{3}|\h{6})\z/

  # The header image goes as uploaded when the platform takes it as it is (its
  # asset limit and types); else as a variant big enough for print (A2 at
  # 150 ppi needs about 2500 px on the long side).
  ORIGINAL_TYPES = %w[image/png image/jpeg].freeze
  ORIGINAL_MAX_BYTES = 10.megabytes
  PRINT_VARIANT = { coalesce: true, resize: "3000x3000>", loader: { page: nil } }.freeze

  def self.call(projekt_phase:, project:, client:)
    new(projekt_phase: projekt_phase, project: project, client: client).call
  end

  def initialize(projekt_phase:, project:, client:)
    @projekt_phase = projekt_phase
    @project = project
    @client = client
  end

  # :applied or :skipped
  def call
    return :skipped unless applicable?

    logo_asset_id = upload_assets

    look = @client.projects.update(@project["id"], look_attributes(logo_asset_id))
    @limits = look.to_h["content_limits"].presence || FALLBACK_LIMITS
    @client.projects.update(@project["id"], content: content)

    :applied
  end

  private

    def applicable?
      @project["tafel_source"] == "design" && !content?
    end

    def content?
      content = @project["content"].to_h

      TEXT_KEYS.any? { |key| content[key].to_s.strip.present? } ||
        Array(content["leitfragen"]).any? { |text| text.to_s.strip.present? }
    end

    def look_attributes(logo_asset_id)
      design = { template: STYLE_DIRECTION }
      design[:logo_asset_id] = logo_asset_id if logo_asset_id

      attributes = { design: design, style_direction: STYLE_DIRECTION }
      attributes[:brand_colors] = { primary: color } if color
      attributes
    end

    def content
      {
        platform_header: cut(Setting["org_name"], limit("platform_header")),
        headline: cut(projekt.title, limit("headline")),
        thema: cut(survey_attributes.description, limit("thema")),
        online_hinweis: cut(ONLINE_HINWEIS, limit("online_hinweis")),
        printed_url: printed_url
      }.compact_blank
    end

    def printed_url
      url = survey_attributes.absolute_url.to_s.sub(%r{\Ahttps?://}i, "")

      url if url.present? && url.length <= limit("printed_url")
    end

    # The limits the platform reported for the template just set; the plan caps
    # only when it reported none.
    def limit(key)
      @limits[key].presence || FALLBACK_LIMITS.fetch(key)
    end

    def cut(text, limit)
      Mitmachbox::WordCut.call(text, limit)
    end

    # The first usable hex of the projekt, its page and the instance, as #rrggbb.
    def color
      return @color if defined?(@color)

      @color = [projekt.color, projekt.page&.brand_color, Setting["brand_color"]]
        .filter_map { |value| normalize_hex(value) }
        .first
    end

    def normalize_hex(value)
      value = value.to_s.strip
      return unless value.match?(HEX_COLOR)

      hex = value.delete_prefix("#").downcase
      hex = hex.chars.map { |char| char * 2 }.join if hex.length == 3

      "##{hex}"
    end

    # Uploads the header image and the logo and returns the logo's asset id.
    # The header image is only uploaded so the admin can pick it: the "klar"
    # template has no picture slot. An asset the board already holds (same
    # filename) is reused, not uploaded again. A refused upload (422) leaves
    # that asset out; every other error propagates.
    def upload_assets
      @assets = Array(@project["assets"]).dup
      header = header_image_file
      logo = logo_file

      ensure_uploaded(header) if header
      logo ? ensure_uploaded(logo) : nil
    end

    # The asset id of the file on the board, nil when the upload was refused.
    def ensure_uploaded(file)
      existing = @assets.find { |asset| same_file?(asset, file) }
      return existing["id"] if existing

      known_ids = @assets.filter_map { |asset| asset["id"] }
      updated = @client.projects.upload_asset(
        @project["id"], io: StringIO.new(file[:data]), filename: file[:filename], content_type: file[:content_type],
                        width: file[:width], height: file[:height]
      )
      @assets = Array(updated["assets"]).dup

      (asset_ids(updated) - known_ids).first
    rescue Mitmachbox::ValidationError => e
      Rails.logger.warn("[Mitmachbox] Board default asset not uploaded: #{e.class} (#{file[:filename]})")
      nil
    end

    # The platform's assets carry no byte size today, so a file is matched by
    # its filename; a size, should the platform report one, has to agree too.
    def same_file?(asset, file)
      return false unless asset["filename"] == file[:filename]

      size = asset["byte_size"] || asset["size"]
      size.nil? || size.to_i == file[:data].bytesize
    end

    def asset_ids(project_json)
      Array(project_json["assets"]).filter_map { |asset| asset["id"] }
    end

    def header_image_file
      image = projekt.page&.image
      attachment = image&.attachment
      return unless attachment&.attached?

      blob = attachment.blob
      return file_of(blob) if original_printable?(blob) || !blob.variable?

      format = blob.content_type == "image/png" ? :png : :jpg
      variant = image.attachment_variant(**PRINT_VARIANT, format: format).processed
      data = variant.download
      width, height = Mitmachbox::ImageSize.of_data(data)

      { data: data, filename: variant.filename.to_s, content_type: variant.content_type,
        width: width, height: height }
    end

    def original_printable?(blob)
      ORIGINAL_TYPES.include?(blob.content_type) && blob.byte_size <= ORIGINAL_MAX_BYTES
    end

    def logo_file
      blob = SiteCustomization::Image.find_by(name: LOGO_NAME)&.image
      return unless blob&.attached?

      file_of(blob.blob)
    end

    def file_of(blob)
      width, height = dimensions_of(blob)

      { data: blob.download, filename: blob.filename.to_s, content_type: blob.content_type,
        width: width, height: height }
    end

    # From the blob's metadata, analysed first when that has not happened yet.
    # None for a vector logo (SVG) and for a file that cannot be measured.
    def dimensions_of(blob)
      return Mitmachbox::ImageSize::NONE unless ORIGINAL_TYPES.include?(blob.content_type)

      blob.analyze unless blob.metadata["width"].present? && blob.metadata["height"].present?
      [blob.metadata["width"], blob.metadata["height"]]
    rescue StandardError => e
      Rails.logger.warn("[Mitmachbox] Board default asset not measured: #{e.class} (#{blob.filename})")
      Mitmachbox::ImageSize::NONE
    end

    def projekt
      @projekt_phase.projekt
    end

    def survey_attributes
      @survey_attributes ||= Mitmachbox::SurveyAttributes.new(@projekt_phase)
    end
end
