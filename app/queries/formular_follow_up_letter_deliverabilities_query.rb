class FormularFollowUpLetterDeliverabilitiesQuery < ApplicationQuery
  def initialize(letters, confirmation_email_field)
    @letters = letters
    @confirmation_email_field = confirmation_email_field
  end

  def call
    recipients = FormularFollowUpLetterRecipient.where(formular_follow_up_letter_id: @letters.map(&:id))
    selected_counts = recipients.group(:formular_follow_up_letter_id).count
    deliverable_counts = recipients.deliverable.group(:formular_follow_up_letter_id).count

    @letters.to_h do |letter|
      deliverability = FormularFollowUpLetterDeliverability.new(
        confirmation_field_present: @confirmation_email_field.present?,
        selected_count: selected_counts.fetch(letter.id, 0),
        deliverable_count: deliverable_counts.fetch(letter.id, 0)
      )

      [letter.id, deliverability]
    end
  end
end
