class ProjektPointOfInterestCategory < ApplicationRecord
  ALLOWED_ICON_CONTENT_TYPES = %w[image/svg+xml image/png image/jpeg].freeze
  MAX_ICON_BYTE_SIZE = 512.kilobytes

  belongs_to :projekt_phase
  belongs_to :masterportal_collection, optional: true
  has_many :projekt_point_of_interest_pins, dependent: :nullify
  has_one_attached :icon_image

  before_validation :sanitize_uploaded_svg_icon_image

  validates :name, presence: true
  validates :color, presence: true
  validates :icon, presence: true
  validate :icon_image_content_type
  validate :icon_image_size

  scope :ordered, -> { order(name: :asc) }
  scope :collection_backed, -> { where.not(masterportal_collection_id: nil) }
  scope :manual, -> { where(masterportal_collection_id: nil) }

  def collection_backed?
    masterportal_collection_id.present?
  end

  def icon_image_path
    return if !icon_image.attached?

    Rails.application.routes.url_helpers.blob_asset_path(icon_image.key)
  end

  def discard_pending_icon_image
    attachment_changes.delete("icon_image")
  end

  private

    def sanitize_uploaded_svg_icon_image
      @invalid_svg_icon_image = false
      svg_source = uploaded_svg_icon_image_source
      return if svg_source.nil?
      return if icon_image_too_large?

      sanitized_svg = Masterportal::SvgSanitizer.sanitize(svg_source)

      if sanitized_svg.nil?
        @invalid_svg_icon_image = true
      else
        replace_icon_image_content(sanitized_svg)
      end
    end

    def uploaded_svg_icon_image_source
      change = attachment_changes["icon_image"]

      if uploaded_svg?(change)
        readable_attachable(change.attachable)
      end
    end

    def uploaded_svg?(change)
      change.is_a?(ActiveStorage::Attached::Changes::CreateOne) &&
        change.blob.content_type == "image/svg+xml"
    end

    def readable_attachable(attachable)
      case attachable
      when Hash
        attachable[:io]
      when ActiveStorage::Blob, String
        nil
      else
        attachable
      end
    end

    def replace_icon_image_content(svg)
      self.icon_image = {
        io: StringIO.new(svg),
        filename: icon_image.filename.to_s,
        content_type: "image/svg+xml"
      }
    end

    def icon_image_content_type
      return if !icon_image.attached?

      if ALLOWED_ICON_CONTENT_TYPES.exclude?(icon_image.blob.content_type)
        errors.add(:icon_image, :invalid_content_type)
      elsif @invalid_svg_icon_image
        errors.add(:icon_image, :invalid_svg)
      end
    end

    def icon_image_size
      return if !icon_image.attached?
      return if !icon_image_too_large?

      errors.add(:icon_image, :too_large)
    end

    def icon_image_too_large?
      icon_image.blob.byte_size > MAX_ICON_BYTE_SIZE
    end
end
