# frozen_string_literal: true

# The form of a formular phase in the new design (Tobias, 06.12.2026, galerie/formulare):
# one sheet with the fields and, beside it, the card "Vor dem Absenden" of the contribution
# form, which ticks every required entry that is filled in and marks what the server sent
# back. On a phone the card is a short block right above the button. A form without required
# entries has no card; its sheet stands alone in the middle.
#
#   render FormularAnswers::SheetComponent.new(formular_answer: answer, formular_fields: fields)
#
# The fields, their names and their hints come from the backend and stay as they are. Labels,
# hints, upload field and checklist are the shared building blocks of the contribution form
# (dt-label, dt-help, dt-upload, dt-checklist). App.FormularSheet keeps the card up to date;
# without scripts the form works as a plain form and the card shows what the server knew.
class FormularAnswers::SheetComponent < ApplicationComponent
  UPLOAD_KINDS = %w[image document].freeze
  CHECKLIST_TEXTS = %w[count progress_label done_state open_state error_state short_open short_errors].freeze

  attr_reader :formular_answer, :formular_fields, :token

  def initialize(formular_answer:, formular_fields:, token: nil)
    @formular_answer = formular_answer
    @formular_fields = formular_fields.to_a
    @token = token.presence
  end

  def render?
    formular_answer.present? && formular_fields.any?
  end

  private

    def errors
      formular_answer.answer_errors || {}
    end

    def answers
      formular_answer.answers || {}
    end

    def section?(field)
      field.kind == "description"
    end

    def upload?(field)
      field.kind.in?(UPLOAD_KINDS)
    end

    def input_fields
      @input_fields ||= formular_fields.reject { |field| section?(field) }
    end

    def required_fields
      @required_fields ||= input_fields.select(&:required?)
    end

    def invalid_fields
      @invalid_fields ||= input_fields.select { |field| errors[field.key].present? }
    end

    def checklist?
      required_fields.any?
    end

    # "optional" stands behind a voluntary entry; the line that explains it only makes sense
    # where a form has both kinds.
    def required_note?
      checklist? && required_fields.size < input_fields.size
    end

    def block_id(field)
      "formular_field_#{field.id}"
    end

    def input_id(field)
      "formular_answer_answers_#{field.key}"
    end

    def input_name(field)
      "formular_answer[answers][#{field.key}]"
    end

    def label_id(field)
      "#{block_id(field)}_label"
    end

    def hint_id(field)
      "#{field.key}_hint"
    end

    def error_id(field)
      "#{field.key}_error"
    end

    def describedby(field)
      ids = []
      ids << hint_id(field) if field.description.present?
      ids << error_id(field) if errors[field.key].present?
      ids.join(" ").presence
    end

    def input_options(field, **extra)
      {
        id: input_id(field),
        class: ["formular-input", extra.delete(:class)].compact.join(" "),
        autocomplete: "off",
        aria: {
          required: (true if field.required?),
          invalid: (true if errors[field.key].present?),
          describedby: describedby(field)
        },
        data: { formular_input: true }
      }.merge(extra)
    end

    def dropdown_options(field)
      (field.drop_down_options&.split(",") || []).map(&:strip)
    end

    # One id per choice of a checkbox field, so each box has a label of its own.
    def choice_id(field, index)
      "#{input_id(field)}_#{index}"
    end

    def ticked?(field, choice)
      Array(answers[field.key]).include?(choice)
    end

    def filled?(field)
      case field.kind
      when "image"
        formular_answer.formular_answer_images.any? { |image| image.formular_field_key == field.key }
      when "document"
        formular_answer.formular_answer_documents.any? { |document| document.formular_field_key == field.key }
      else
        answers[field.key].present?
      end
    end

    def state(field)
      return "error" if errors[field.key].present?

      filled?(field) ? "done" : "open"
    end

    def done_count
      required_fields.count { |field| state(field) == "done" }
    end

    def complete?
      done_count == required_fields.size
    end

    def share
      return 0 if required_fields.empty?

      (done_count * 100.0 / required_fields.size).round
    end

    def checklist_classes
      [("dt-complete" if complete?), ("dt-has-errors" if invalid_fields.any?)].compact.join(" ")
    end

    def shared_text(key, **options)
      t("custom.user_resources.sheet.checklist.#{key}", **options)
    end

    def own_text(key, **options)
      t("custom.formular_answer.sheet.#{key}", **options)
    end

    def count_text
      shared_text("count", done: done_count, total: required_fields.size)
    end

    def progress_text
      shared_text("progress_label", done: done_count, total: required_fields.size)
    end

    def note_text
      return shared_text("note_errors", count: invalid_fields.size) if invalid_fields.any?

      own_text(complete? ? "checklist.note_complete" : "checklist.note_open")
    end

    def short_title
      return shared_text("short_errors") if invalid_fields.any?

      complete? ? own_text("checklist.note_complete") : shared_text("short_open")
    end

    def summary_title
      own_text("errors_title", count: invalid_fields.size)
    end

    # What App.FormularSheet writes while somebody fills in the form. The patterns keep their
    # %{...} places; the script fills them.
    def script_texts
      texts = CHECKLIST_TEXTS.index_with { |key| I18n.t("custom.user_resources.sheet.checklist.#{key}") }

      texts.merge(
        "note_open" => own_text("checklist.note_open"),
        "note_complete" => own_text("checklist.note_complete"),
        "note_errors_one" => shared_text("note_errors", count: 1),
        "note_errors_other" => I18n.t("custom.user_resources.sheet.checklist.note_errors.other"),
        "errors_title_one" => own_text("errors_title", count: 1),
        "errors_title_other" => I18n.t("custom.formular_answer.sheet.errors_title.other"),
        "remove_image" => t("custom.formular_answer.upload.remove_image")
      ).to_json
    end
end
