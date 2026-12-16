# frozen_string_literal: true

# Three numbers above the chart of the dashboard an author has for an entry: the supports
# (with the goal and a bar where the phase asks for a quorum, as the support area of the
# entry does), the comments and the days the entry is online. Nothing is counted anew.
class Proposals::DashboardFiguresComponent < ApplicationComponent
  attr_reader :proposal

  delegate :projekt_phase_feature?, to: :helpers

  def initialize(proposal)
    @proposal = proposal
  end

  def render?
    proposal.published?
  end

  def supports
    proposal.total_votes
  end

  # A vote in favour and against has no goal and is no support.
  def rating?
    phase_feature?("resource.enable_up_and_down_voting")
  end

  def supports_label
    rating? ? t("custom.proposals.dashboard.figures.votes") : t("custom.proposals.dashboard.figures.supports")
  end

  # The supports the phase asks for; none without a quorum.
  def needed
    return 0 if rating? || !phase_feature?("resource.quorum_for_proposals")

    proposal.custom_votes_needed_for_success.to_i
  end

  def goal?
    needed.positive?
  end

  def progress
    return 0 unless goal?

    [(supports * 100.0 / needed).round, 100].min
  end

  def comments?
    proposal.projekt_phase.blank? || phase_feature?("resource.show_comments")
  end

  def days_online
    (Date.current - proposal.published_at.to_date).to_i
  end

  def heading_id
    "dt-dashboard-figures-title"
  end

  private

    def phase_feature?(key)
      projekt_phase_feature?(proposal.projekt_phase, key)
    end
end
