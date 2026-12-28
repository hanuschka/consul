class AdminImage < ApplicationRecord
  include AdminUploadable

  belongs_to :user, optional: true

  ALLOWED_CONTENT_TYPES = %w[image/jpg image/jpeg image/png image/gif image/webp image/avif].freeze
  UNPROCESSED_CONTENT_TYPES = %w[image/gif].freeze
  ORIGINAL_PREVIEW_CONTENT_TYPES = (UNPROCESSED_CONTENT_TYPES + %w[image/svg+xml]).freeze
  MAX_FILE_SIZE = 10.megabytes

  CONTENT_BLOCK_THUMB_WIDTH = 1200
  CONTENT_BLOCK_THUMB_HEIGHT = 1000
  MAX_CREDITS_LENGTH = 255

  # Shown as a label on every content block image that displays this file,
  # see ContentBlocks::ImageCredits.
  normalizes :credits, with: ->(credits) { credits.strip }

  validates :credits, length: { maximum: MAX_CREDITS_LENGTH }
  validates(
    :storage_data,
    file_content_type: { allow: ALLOWED_CONTENT_TYPES },
    file_size: { less_than: MAX_FILE_SIZE },
    if: :storage_data_changing?
  )

  def self.humanized_allowed_content_types
    Setting.humanized_content_types_for("images", ALLOWED_CONTENT_TYPES)
           .split(", ").uniq.join(", ")
  end

  def attach_processed_upload(upload, max_width: 3000, max_height: 2000)
    if !upload.is_a?(ActionDispatch::Http::UploadedFile)
      return
    end

    if !processable_content_type?(upload.content_type)
      return attach_uploaded_file(upload)
    end

    compressed_image = ImageUploadCompressor.call(
      upload.path,
      content_type: upload.content_type,
      max_width: max_width,
      max_height: max_height
    )

    attach_uploaded_file(upload, compressed_image)
  end

  def url_content(editor_id: nil)
    if !resizable?
      original_path
    elsif absolute_path?(editor_id)
      blob_variant_url(storage_data.blob.key, host: Setting["url"], w: 1500, h: 2000)
    else
      blob_variant_path(storage_data.blob.key, w: 1500, h: 2000)
    end
  end

  def url_thumb(editor_id: nil)
    return original_preview_path if !resizable?

    rails_representation_url(
      storage_data.variant(resize_to_fill: [190, 190]), only_path: true
    )
  end

  def custom_thumb_url(width: nil, height: nil, pad: 0)
    return original_preview_path if !resizable?

    if width.present?
      width = width + pad
    end

    if height.present?
      height = height + pad
    end

    rails_representation_url(
      storage_data.variant(
        resize_to_fit: [width, height],
        saver: { quality: 88 }
      ),
      only_path: true
    )
  end

  def content_block_thumb_url
    return original_path if !resizable?

    blob_variant_path(
      storage_data.blob.key,
      w: CONTENT_BLOCK_THUMB_WIDTH,
      h: CONTENT_BLOCK_THUMB_HEIGHT
    )
  end

  def gallery_thumb_url
    # custom_thumb_url(
    #   width: 205,
    #   height: 180
    # )
    return original_preview_path if !resizable?

    rails_representation_url(
      storage_data.variant(
        resize_to_fill: [210, nil],
        saver: { quality: 90 }
      ),
      only_path: true
    )
  end

  def previewable?
    return true if resizable?
    return false if !storage_data.attached?

    ORIGINAL_PREVIEW_CONTENT_TYPES.include?(storage_data.blob.content_type)
  end

  private

    def resizable?
      return false if !storage_data.attached?

      blob = storage_data.blob

      UNPROCESSED_CONTENT_TYPES.exclude?(blob.content_type) && blob.variable?
    end

    def original_path
      return nil if !storage_data.attached?

      blob_asset_path(storage_data.blob.key)
    end

    def original_preview_path
      return nil if !previewable?

      original_path
    end

    def storage_data_changing?
      attachment_changes.key?("storage_data")
    end

    def processable_content_type?(content_type)
      ALLOWED_CONTENT_TYPES.include?(content_type) &&
        !UNPROCESSED_CONTENT_TYPES.include?(content_type)
    end
end
