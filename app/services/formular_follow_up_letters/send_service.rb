class FormularFollowUpLetters::SendService < ApplicationService
  def initialize(letter)
    @letter = letter
  end

  def call
    FormularFollowUpLetters::RefreshDraftRecipientEmailsService.call(@letter.formular)
    deliverability = @letter.deliverability

    if !deliverability.sendable?
      return ServiceResult.failure(error: deliverability.reason)
    end

    @letter.transaction do
      @letter.update!(sent_at: Time.zone.today)
      @letter.delay.deliver
    end

    ServiceResult.success(recipients_count: deliverability.deliverable_count)
  end
end
