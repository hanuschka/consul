# The organisation's permanent board (Dauertafel). One per organisation, so
# there is no id in any path except for an asset.
class Mitmachbox::Resources::Dauertafel < Mitmachbox::Resources::Base
  PDF_MIME_TYPE = "application/pdf".freeze
  FALLBACK_MIME_TYPE = "application/octet-stream".freeze

  # Nil while the organisation has no Dauertafel: the platform answers 404, and
  # a null or empty body counts the same.
  def find
    client.get("/dauertafel").presence
  rescue Mitmachbox::NotFoundError
    nil
  end

  def options
    client.get("/dauertafel/options")
  end

  # Creates (201) or changes (200) the Dauertafel.
  def update(attributes)
    client.put("/dauertafel", body: attributes)
  end

  # Raw bytes. The platform renders them on request, so they wait longer for
  # the answer. The plate PDF is the print file and counts as printed; the PNG
  # is only a preview.
  def plate_pdf = download("platte.pdf")

  def template_pdf = download("vorlage.pdf")

  def plate_png = download("platte.png")

  # One style card: the plate in that style with the saved colours,
  # pictures and texts (the platform's style-previews).
  def style_png(style) = download("style-previews/#{segment(style)}")

  # A finished plate PDF; the answer carries the platform check report.
  def upload_plate(file:, filename:)
    client.post_multipart("/dauertafel/plate-upload", file: file, filename: filename, content_type: PDF_MIME_TYPE)
  end

  def delete_plate_upload
    client.delete("/dauertafel/plate-upload")
  end

  # role is logo, image or strip_logo. width and height (pixels) let the
  # platform warn about a picture too small to print; both or neither are sent.
  def upload_asset(file:, filename:, role:, width: nil, height: nil)
    fields = { role: role }
    fields.merge!(width: width.to_s, height: height.to_s) if width.present? && height.present?

    client.post_multipart(
      "/dauertafel/assets",
      file: file, filename: filename, content_type: content_type_for(filename), fields: fields
    )
  end

  def delete_asset(asset_id)
    client.delete("/dauertafel/assets/#{segment(asset_id)}")
  end

  private

    def download(file)
      client.get_raw("/dauertafel/#{file}", read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT)
    end

    def content_type_for(filename)
      Marcel::MimeType.for(name: filename.to_s).presence || FALLBACK_MIME_TYPE
    end
end
