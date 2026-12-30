# frozen_string_literal: true

# One file in the upload field of a formular (FormularAnswers::UploadComponent). The classes
# direct-upload, attachment-actions, file-name, action-add, action-remove and
# progress-bar-placeholder are the hooks of App.Imageable and App.Documentable.
class FormularAnswers::UploadRowComponent < ApplicationComponent
  attr_reader :f, :formular_answer, :formular_field
  delegate :render_image, to: :helpers

  def initialize(f:, formular_field:, formular_answer:)
    @f = f
    @formular_field = formular_field
    @formular_answer = formular_answer
  end

  private

    def attachment
      f.object
    end

    def image?
      formular_field.kind == "image"
    end

    def stored?
      attachment.persisted? || attachment.cached_attachment.present?
    end

    def preview?
      image? && attachment.attachment.attached? && attachment.attachment.image?
    end

    def icon
      image? ? "image" : "file-pdf"
    end

    def remove_label
      t("custom.formular_answer.upload.#{image? ? "remove_image" : "remove_document"}")
    end

    def remove_icon
      tag.i(class: "fa fa-trash", aria: { hidden: true })
    end

    # A file that is uploaded but not saved yet is taken out of the page; a row without a file
    # and a saved file go the way of cocoon.
    # "remove-nested" keeps the link in a row whose upload failed, so the row can be taken away.
    def remove_link
      options = { title: remove_label, aria: { label: remove_label }}

      if !attachment.persisted? && attachment.cached_attachment.present?
        link_to remove_icon, "#", class: "delete attachment-remove-icon remove-cached-attachment", **options
      else
        link_to_remove_association remove_icon, f,
                                   class: "delete attachment-remove-icon remove-nested #{image? ? "remove-image" : "remove-document"}",
                                   **options
      end
    end

    def file_field
      f.file_field :attachment,
                   label: t("custom.formular_answer.upload.#{image? ? "image_button" : "document_button"}"),
                   label_options: { class: ["dt-upload-button", ("hide" if stored?)].compact.join(" ") },
                   accept: image? ? ".jpg,.jpeg,.png" : ".pdf",
                   class: image? ? "js-image-attachment" : "js-document-attachment",
                   data: { url: direct_upload_path }
    end

    def direct_upload_path
      formular_answer_attachment_direct_uploads_path(
        "direct_upload[formular_answer_id]": formular_answer.id,
        "direct_upload[formular_field_key]": formular_field.key
      )
    end
end
