# Clears away the drafts nobody can hand in any more: SavableAsDraft::KEPT_AFTER_DEADLINE after the
# end of their phase, or once their phase is gone altogether.
class ContributionDrafts::DeleteExpiredJob < ApplicationJob
  queue_as :default

  def perform
    [::Proposal, ::Budget::Investment].each do |resource_class|
      resource_class.saved_drafts.find_each { |draft| delete(draft) if draft.draft_expired? }
    end
  end

  private

    # One draft that cannot be deleted must not keep the others.
    def delete(draft)
      draft.delete_saved_draft!
    rescue ActiveRecord::ActiveRecordError => e
      Sentry.capture_exception(e, extra: { draft: "#{draft.class.name}##{draft.id}" })
    end
end
