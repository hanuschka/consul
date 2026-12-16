class FormularFollowUpLetters::UpdateRecipientsService < ApplicationService
  def initialize(letter, shown_answer_ids:, chosen_answer_ids:)
    @letter = letter
    @shown_answer_ids = shown_answer_ids
    @chosen_answer_ids = chosen_answer_ids
  end

  def call
    shown_ids = own_answer_ids(@shown_answer_ids)
    chosen_ids = own_answer_ids(@chosen_answer_ids) & shown_ids
    selected_ids = @letter.recipients.where(formular_answer_id: shown_ids).pluck(:formular_answer_id)

    @letter.transaction do
      @letter.recipients.where(formular_answer_id: shown_ids - chosen_ids).delete_all
      add_recipients(chosen_ids - selected_ids)
    end
  end

  private

    def own_answer_ids(answer_ids)
      FormularAnswer.where(id: answer_ids, formular_id: @letter.formular_id).ids
    end

    def add_recipients(answer_ids)
      return if answer_ids.empty?

      rows = answer_ids.map do |answer_id|
        {
          formular_follow_up_letter_id: @letter.id,
          formular_answer_id: answer_id,
          subscription_token: FormularFollowUpLetterRecipient.generate_subscription_token
        }
      end

      FormularFollowUpLetterRecipient.insert_all(rows)
    end
end
