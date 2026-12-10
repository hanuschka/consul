# frozen_string_literal: true

# The upload field of a formular in the new design: the frame of the contribution form
# (dt-upload) with a tile, what may be uploaded and the button. A tap on the frame adds the
# row of the file (cocoon) and opens the file window (App.FormularSheet); with a file chosen
# the row stands in place of the frame. One file per field, as the hint has always said.
# The upload itself is the direct upload of App.Imageable and App.Documentable.
class FormularAnswers::UploadComponent < ApplicationComponent
  attr_reader :f, :formular_field, :labelled_by, :described_by

  def initialize(f:, formular_field:, labelled_by:, described_by: nil)
    @f = f
    @formular_field = formular_field
    @labelled_by = labelled_by
    @described_by = described_by
  end

  private

    def formular_answer
      f.object
    end

    def image?
      formular_field.kind == "image"
    end

    def association
      image? ? :formular_answer_images : :formular_answer_documents
    end

    def block_id
      "formular-upload-#{formular_field.id}"
    end

    def limits_id
      "#{block_id}-limits"
    end

    def icon
      image? ? "image" : "file-pdf"
    end

    def empty_title
      t("custom.user_resources.sheet.#{image? ? "image_empty_title" : "documents_empty_title"}")
    end

    def limits
      if image?
        t("custom.formular_answer.upload.limits",
          formats: FormularAnswerImage.humanized_accepted_content_types.upcase,
          size: FormularAnswerImage.max_file_size)
      else
        t("custom.formular_answer.upload.limits", formats: "PDF", size: FormularAnswerDocument.new.max_file_size)
      end
    end

    def button_text
      t("custom.formular_answer.upload.#{image? ? "image_button" : "document_button"}")
    end

    def add_link_options
      {
        force_non_association_create: true,
        partial: "custom/formular_answers/upload_row",
        id: "#{block_id}-add",
        role: "button",
        class: ["dt-upload", "formular-upload--add", "js-formular-upload-add",
                ("js-new-image-link" if image?)].compact.join(" "),
        aria: { describedby: [limits_id, described_by].compact.join(" ") },
        render_options: { locals: { formular_field: formular_field, formular_answer: formular_answer }},
        data: { association_insertion_node: "##{block_id}", association_insertion_method: "append" }
      }
    end
end
