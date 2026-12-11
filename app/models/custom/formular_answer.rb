class FormularAnswer < ApplicationRecord
  has_many :formular_follow_up_letter_recipients

  has_many :formular_answer_images, dependent: :destroy
  accepts_nested_attributes_for :formular_answer_images, allow_destroy: true, update_only: true

  has_many :formular_answer_documents, dependent: :destroy
  accepts_nested_attributes_for :formular_answer_documents, allow_destroy: true, update_only: true

  belongs_to :formular
  belongs_to :submitter, class_name: "User", foreign_key: "submitter_id", optional: true
  delegate :formular_fields, to: :formular

  attr_accessor :answer_errors

  # The answer to a field as one line of text: the ticked choices of a checkbox field are
  # joined with commas, or with semicolons once a ticked choice contains a comma itself;
  # every other answer stays as it was given.
  def answer_text(formular_field)
    value = answers.to_h[formular_field.key]
    return value unless value.is_a?(Array)

    ticked = value.compact_blank
    ticked.join(ticked.any? { |choice| choice.to_s.include?(",") } ? "; " : ", ")
  end

  def email_address
    answers[email_formular_field&.key]
  end

  def email_subject
    email_formular_field.options["email_for_confirmation_subject"]
  end

  def email_text
    email_formular_field.options["email_for_confirmation_text"]
  end

  private

    def email_formular_field
      @email_formular_field ||= formular.formular_fields
        .where(kind: "email").where("options ->> 'email_for_confirmation' = ?", "1").first
    end
end
