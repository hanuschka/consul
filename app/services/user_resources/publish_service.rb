# The one way a drafted contribution becomes public. Four flows reached this
# point separately -- the ordinary form, the AI flow, the similar-contributions
# check and the WhatsApp bot -- and each had its own idea of what publishing
# entails, so whether a contribution notified the projekt's followers, mailed
# its author a confirmation, or became findable by anyone else's similarity
# check depended on which door it came through.
#
# Moderation is decided here too, so no door can publish a proposal past a phase
# that requires admin acceptance. The caller still owns everything else that
# belongs to the submission rather than to the publication: validation and the
# phase's criteria evaluation.
class UserResources::PublishService < ApplicationService
  def initialize(resource)
    @resource = resource
  end

  def call
    hold_for_moderation
    leave_saved_drafts
    resource.update!(draft: false)

    release
    request_translations
    record_for_similarity_checks
    notify_author

    resource
  end

  private

    attr_reader :resource

    # A contribution written over weeks came in today: lists sort by this date and proposals
    # are archived by it.
    def leave_saved_drafts
      return if !resource.saved_draft?

      resource.assign_attributes(created_at: Time.current, saved_as_draft_at: nil)
    end

    # Investments have no admin_accepted column, and the budget flows publish
    # them outright.
    def hold_for_moderation
      return if investment?

      ::Proposals::HoldForModerationService.call(resource)
    end

    # Proposal#publish stamps published_at and runs the projekt's follower
    # notifications. An investment has no such method, so it is stamped here and
    # given the notifier of its own.
    def release
      return resource.publish if !investment?

      resource.update!(published_at: Time.current)

      ::NotificationServices::NewBudgetInvestmentNotifier.call(resource.id)
    end

    def request_translations
      ::MachineTranslation::Enqueuer.call_for_published(resource)
    end

    # Without the embedding the contribution exists for readers but not for the
    # check, so nobody submitting the same idea later would ever be shown it.
    def record_for_similarity_checks
      ::SimilarContributions::RecordGroupJob.perform_later(resource)
      ::SimilarContributions::EmbedJob.perform_later(resource)
    end

    def notify_author
      if investment?
        ::Mailer.budget_investment_created(resource).deliver_later
      else
        ::Mailer.proposal_created(resource).deliver_later
      end
    end

    def investment?
      resource.is_a?(::Budget::Investment)
    end
end
