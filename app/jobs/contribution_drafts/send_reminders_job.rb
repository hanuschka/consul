# Reminds whoever has put a contribution aside that the time for handing it in runs out: once per
# draft, SavableAsDraft::REMINDED_BEFORE_DEADLINE before the end.
class ContributionDrafts::SendRemindersJob < ApplicationJob
  queue_as :default

  def perform
    [::Proposal, ::Budget::Investment].each do |resource_class|
      resource_class.saved_drafts.where(draft_reminder_sent_at: nil).find_each do |draft|
        remind(draft) if draft.draft_reminder_due?
      end
    end
  end

  private

    # Stamped first: rather no reminder than a second one.
    def remind(draft)
      draft.update_column(:draft_reminder_sent_at, Time.current)

      Mailer.draft_reminder(draft).deliver_later
    end
end
