class FormularFollowUpLetter < ApplicationRecord
  belongs_to :formular
  delegate :projekt_phase, to: :formular
  has_many :email_activities, as: :actionable, inverse_of: :actionable, dependent: :restrict_with_error

  has_many :recipients, dependent: :destroy,
    class_name: "FormularFollowUpLetterRecipient", inverse_of: :formular_follow_up_letter
  has_many :formular_answers, through: :recipients

  def formular_answer_ids=(ids)
    super(FormularAnswer.where(id: ids, formular_id: formular_id).ids)
  end

  def draft?
    sent_at.nil?
  end

  def deliverability
    FormularFollowUpLetterDeliverabilitiesQuery.call([self], formular.confirmation_email_field).fetch(id)
  end

  def deliver
    run_at = Time.current

    recipients_in_batches.each do |recipients_batch|
      recipients_batch.each do |recipient|
        Mailer.delay(run_at: run_at).formular_follow_up_letter(self, recipient)
        log_delivery(recipient.email)
      end
      run_at += 20.minutes
    end
  end

  def recipients_in_batches
    recipients.deliverable.find_in_batches(batch_size: 1000)
  end

  private

    def log_delivery(email)
      EmailActivity.log(email, self)
    end
end
