module Attachable
  extend ActiveSupport::Concern

  included do
    has_one_attached :attachment
    attr_reader :cached_attachment

    validates :attachment,
      presence: true,
      file_content_type: {
        allow: ->(record) { record.accepted_content_types },
        if: -> { association_class && new_attachment? },
        message: ->(record, *) do
          I18n.t("#{record.model_name.plural}.errors.messages.wrong_content_type",
                 content_type: record.attachment_content_type,
                 accepted_content_types: record.class.humanized_accepted_content_types)
        end
      },
      file_size: {
        less_than_or_equal_to: ->(record) { record.max_file_size.megabytes },
        if: -> { association_class && new_attachment? },
        message: ->(record, *) do
          I18n.t("#{record.model_name.plural}.errors.messages.in_between",
                 min: "0 Bytes",
                 max: "#{record.max_file_size} MB")
        end
      }

    before_validation :set_attachment_from_cached_attachment, if: :new_cached_attachment?
    after_validation :verify_presence # custom
  end

  def association_class
    type = send("#{association_name}_type")

    type.constantize if type.present?
  end

  def set_cached_attachment_from_attachment
    self.cached_attachment = attachment.signed_id
  end

  def cache_attachment_for_rerender
    return unless attachment.attached?

    attachment.blob.save! unless attachment.blob.persisted?
    set_cached_attachment_from_attachment
  end

  def set_attachment_from_cached_attachment
    self.attachment = cached_attachment
  end

  # A stored file gives way to an upload that waits in the cache: that is how a file is
  # replaced on an edit page. It happens on assignment, because a stored record nothing
  # else changes on is never validated, and the hook above would not run for it.
  def cached_attachment=(value)
    @cached_attachment = value

    set_attachment_from_cached_attachment if cached_attachment_replaces_attachment?
  end

  # The signed id of the stored file itself changes nothing, and neither does the cache
  # when a file was handed over directly.
  def cached_attachment_replaces_attachment?
    return false unless persisted? && cached_attachment.present? && attachment.attached?
    return false if attachment_changes["attachment"].present?

    blob = ActiveStorage::Blob.find_signed(cached_attachment)

    blob.present? && blob.id != attachment.blob.id
  end

  def new_attachment?
    attachment.attached? && attachment_changes["attachment"].present?
  end

  def new_cached_attachment?
    return false if cached_attachment.blank? || directly_uploaded?

    !attachment.attached? || attachment.blob.signed_id != cached_attachment
  end

  def directly_uploaded?
    change = attachment_changes["attachment"]

    change.respond_to?(:attachable) && !change.attachable.is_a?(String)
  end

  def changed_for_autosave?
    super || new_cached_attachment?
  end

  def attachment_file_name
    attachment.filename.to_s if attachment.attached?
  end

  def attachment_content_type
    attachment.blob.content_type if attachment.attached?
  end

  def attachment_file_size
    if attachment.attached?
      attachment.blob.byte_size
    else
      0
    end
  end

  def file_path
    ActiveStorage::Blob.service.path_for(attachment.blob.key)
  end

  def verify_presence #custom
    errors.add(:attachment, :blank) unless attachment.attached?
  end
end
