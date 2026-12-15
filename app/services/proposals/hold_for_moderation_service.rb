# proposals.admin_accepted defaults to true, so a proposal is accepted unless
# its phase moderates every submission. Every citizen publish path runs this
# before publishing, while published_at is still empty: Proposal#draft? reads
# that column, so the author is not told about a moderation decision that
# nobody has made yet.
class Proposals::HoldForModerationService < ApplicationService
  def initialize(proposal)
    @proposal = proposal
  end

  def call
    return if !moderated?

    @proposal.update!(admin_accepted: false)
  end

  private

    def moderated?
      @proposal.projekt_phase.feature?("general.require_admin_acceptance")
    end
end
