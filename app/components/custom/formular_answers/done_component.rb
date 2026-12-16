# frozen_string_literal: true

# What stands in place of a formular after it was sent (Tobias, 06.12.2026, galerie/formulare):
# a card with the thanks; the answers can be opened below it.
class FormularAnswers::DoneComponent < ApplicationComponent
  attr_reader :formular_answer, :formular_fields

  def initialize(formular_answer:, formular_fields:, notification: nil)
    @formular_answer = formular_answer
    @formular_fields = formular_fields.to_a.reject { |field| field.kind == "description" }
    @notification = notification
  end

  private

    def title
      @notification.presence || t("custom.formular_answer.notifications.success")
    end

    def answer(field)
      formular_answer.answer_text(field).presence
    end

    def image(field)
      formular_answer.formular_answer_images.find_by(formular_field_key: field.key)
    end

    def documents(field)
      formular_answer.formular_answer_documents.where(formular_field_key: field.key)
    end
end
