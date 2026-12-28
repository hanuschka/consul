class FormularFollowUpLetters::SendService < ApplicationService
  def initialize(letter)
    @letter = letter
  end

  def call
    @letter.with_lock do
      if @letter.draft?
        send_draft
      else
        ServiceResult.failure(error: :already_sent)
      end
    end
  end

  private

    def send_draft
      FormularFollowUpLetters::RefreshDraftRecipientEmailsService.call(@letter.formular)
      deliverability = @letter.deliverability

      if !deliverability.sendable?
        return ServiceResult.failure(error: deliverability.reason)
      end

      @letter.update!(sent_at: Time.zone.today)
      @letter.delay.deliver

      ServiceResult.success(recipients_count: deliverability.deliverable_count)
    end
end
