require "base64"

# The images of the archive PDF as data URIs. Chrome renders the document without a session
# and without waiting for a download, so every image travels inside the document. Only files
# of this instance are read: uploads (by blob key or signed id) and files in public/. For any
# other address the answer is nil and the document names the image with its link instead.
class PdfServices::ArchiveImages
  # An A4 page shows at most 180 mm: 1400 px are plenty, also for a print. Camera data of a
  # photo, its place among them, never reach the document.
  VARIANT = { resize_to_limit: [1400, 1800], saver: { quality: 80 }}.freeze
  # Files that cannot be shrunk (SVG, GIF) are only inlined up to this size.
  INLINE_MAX_BYTES = 3.megabytes
  IMAGE_TYPES = %w[image/png image/jpeg image/gif image/webp image/svg+xml].freeze

  SIGNED_BLOB_ID = ContentBlocks::ImageCredits::SIGNED_BLOB_ID
  BLOB_KEY = %r{\A/(?:blobs|ckeditor/assets)/([^/?#]+)}

  def initialize(base_url:)
    @base_url = base_url
    @uris = {}
  end

  def data_uri(address)
    address = address.to_s.strip
    return address if address.start_with?("data:image/")

    path = local_path(address)
    return if path.blank?

    @uris.fetch(path) { @uris[path] = load(path) }
  end

  # The picture of a record (Image), not addressed by a URL.
  def image_uri(image)
    return unless image&.attachment&.attached?

    blob_uri(image.attachment.blob) { image.attachment_variant(**VARIANT) }
  end

  private

    def local_path(address)
      return address if address.start_with?("/") && !address.start_with?("//")
      return if address.exclude?("//")

      uri = URI.parse(address)
      base = URI.parse(@base_url)
      return if uri.host.blank? || uri.host != base.host

      uri.path
    rescue URI::InvalidURIError
      nil
    end

    def load(path)
      if path.include?("/rails/active_storage/")
        blob_uri(ActiveStorage::Blob.find_signed(CGI.unescape(path[SIGNED_BLOB_ID, 1].to_s)))
      elsif (key = path[BLOB_KEY, 1])
        blob_uri(public_blob(key))
      else
        file_uri(path)
      end
    end

    # The same rule as the address itself: BlobsController serves only these records.
    def public_blob(key)
      blob = ActiveStorage::Blob.find_by(key: key) || ActiveStorage::Blob.find_by("LOWER(key) = ?", key.downcase)
      return unless blob
      return unless ActiveStorage::Attachment.exists?(blob_id: blob.id,
                                                      record_type: BlobsController::PUBLIC_RECORD_TYPES)

      blob
    end

    def blob_uri(blob, &variant)
      return if blob.nil? || IMAGE_TYPES.exclude?(blob.content_type)

      if blob.variable? && blob.content_type != "image/gif"
        picture = (variant ? variant.call : blob.variant(**VARIANT, strip: true)).processed
        encode(picture.download, picture.variation.content_type)
      elsif blob.byte_size <= INLINE_MAX_BYTES
        encode(blob.download, blob.content_type)
      end
    rescue StandardError => e
      Rails.logger.warn("[ProjektArchive] Image of blob ##{blob&.id} not inlined: #{e.class}")
      nil
    end

    def file_uri(path)
      file = Rails.public_path.join(CGI.unescape(path[/\A[^?#]+/]).delete_prefix("/")).cleanpath
      return unless file.to_s.start_with?("#{Rails.public_path}/") && file.file?

      type = Marcel::MimeType.for(file, name: file.basename.to_s)
      return if IMAGE_TYPES.exclude?(type) || file.size > INLINE_MAX_BYTES

      encode(file.binread, type)
    end

    def encode(data, content_type)
      "data:#{content_type};base64,#{Base64.strict_encode64(data)}"
    end
end
