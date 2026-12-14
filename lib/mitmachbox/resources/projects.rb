class Mitmachbox::Resources::Projects < Mitmachbox::Resources::Base
  # The only attributes the integration may change. Everything else on the
  # platform project (name, limits, archive state ...) stays with the platform.
  UPDATABLE_KEYS = %w[content design brand_colors style_direction tafel_source foil_source].freeze

  PDF_MIME_TYPE = "application/pdf".freeze

  def find(project_id)
    client.get(project_path(project_id))
  end

  def update(project_id, attributes)
    attributes = attributes.to_h
    unknown = attributes.keys.map(&:to_s) - UPDATABLE_KEYS
    raise ArgumentError, "Attributes not allowed: #{unknown.join(", ")}" if unknown.any?

    client.put(project_path(project_id), body: attributes)
  end

  # Raw PDF / PNG bytes. The platform renders them on request, so they wait
  # longer for the answer than the other calls.
  def tafel_pdf(project_id) = download(project_id, "tafel.pdf")

  def foil_pdf(project_id) = download(project_id, "folie.pdf")

  def tafel_template_pdf(project_id) = download(project_id, "tafel-template.pdf")

  def foil_template_pdf(project_id) = download(project_id, "folien-vorlage.pdf")

  def tafel_png(project_id) = download(project_id, "tafel.png")

  def foil_png(project_id) = download(project_id, "folie.png")

  # One style card: the board in that style with the project's colours, logo
  # and Kopfzeile, the style's example texts elsewhere.
  def style_png(project_id, style) = download(project_id, "style-previews/#{ERB::Util.url_encode(style)}")

  # Logo or picture for the generated board. The platform keeps it as an asset
  # of the project; the integration always uploads with role "asset". width and
  # height (pixels) let the platform warn about a picture too small to print;
  # it does not measure the file itself. Left out when unknown (SVG).
  def upload_asset(project_id, io:, filename:, content_type:, width: nil, height: nil)
    fields = { role: "asset" }
    fields.merge!(width: width.to_s, height: height.to_s) if width.present? && height.present?

    client.post_multipart(
      "#{project_path(project_id)}/files",
      file: io, filename: filename, content_type: content_type, fields: fields
    )
  end

  def delete_asset(project_id, asset_id)
    client.delete("#{project_path(project_id)}/files/#{segment(asset_id)}")
  end

  # A finished board PDF; the answer carries the platform check report.
  def upload_tafel(project_id, io:, filename:)
    client.post_multipart(
      "#{project_path(project_id)}/tafel-upload",
      file: io, filename: filename, content_type: PDF_MIME_TYPE
    )
  end

  def delete_tafel_upload(project_id)
    client.delete("#{project_path(project_id)}/tafel-upload")
  end

  def upload_foil(project_id, io:, filename:)
    client.post_multipart(
      "#{project_path(project_id)}/foil-upload",
      file: io, filename: filename, content_type: PDF_MIME_TYPE
    )
  end

  def delete_foil_upload(project_id)
    client.delete("#{project_path(project_id)}/foil-upload")
  end

  private

    def project_path(project_id)
      "/projects/#{segment(project_id)}"
    end

    def download(project_id, file)
      client.get_raw("#{project_path(project_id)}/#{file}", read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT)
    end
end
