# How many have voted, and where the statistics, the standing so far (after the end: the
# result) and the AI evaluation can be seen. Each appears only where the phase releases
# it; those who evaluate also see what is not yet public, marked as such. The list is the
# same on every page of the poll: the poll itself leads it and the page shown (current)
# is marked. Where it would be the only tile, on its own page, it is left out.
class Polls::InsightsComponent < ApplicationComponent
  # group: the tab of the evaluation whose switch releases the page. With it the mark
  # "Nur für Sie sichtbar" follows the switch at once (studio/Evaluation/base.js).
  Link = Struct.new(:page, :key, :icon, :path, :hidden, :group, :data, keyword_init: true)
  delegate :can?, :poll_ai_analysis_visible?, :poll_evaluation_admin?, to: :helpers
  attr_reader :poll, :compact, :current, :links_only, :extra

  # links_only and extra serve the card after "Abschließen" (round 13): the pages as
  # tiles without the number, and one tile more (extra, list items) after them.
  def initialize(poll:, compact: false, current: nil, links_only: false, extra: nil)
    @poll = poll
    @compact = compact
    @current = current
    @links_only = links_only
    @extra = extra
  end

  def render?
    voters.positive? || links.any? || extra.present?
  end

  # The number only where the phase shows its key figures to the public
  # ("Kennzahlen öffentlich anzeigen"), and only once someone has voted. On the
  # statistics and the standing so far the page itself names it, so not again here.
  def voters
    @voters ||= !links_only && on_poll_page? && phase&.feature?("general.public_kpi_stats") ? poll.voters.count : 0
  end

  def links
    @links ||= [].tap do |list|
      next if phase.blank?

      if current.present?
        list << Link.new(page: "vote", key: "vote", icon: "vote-yea", path: poll_path(poll),
                         hidden: false, data: {})
      end

      if can?(:stats, poll)
        list << Link.new(page: "stats", key: "stats", icon: "chart-pie", path: stats_poll_path(id: poll.id),
                         hidden: hidden?("poll_stats"), group: group("poll_stats"), data: {})
      end

      if can?(:results, poll)
        list << Link.new(page: "results", key: poll.expired? ? "results" : "interim", icon: "chart-bar",
                         path: results_poll_path(id: poll.id), hidden: hidden?("stats"),
                         group: group("stats"), data: { turbolinks: false })
      end

      if poll_ai_analysis_visible?(poll) && Ai::Settings.ai_available?
        list << Link.new(page: "ai", key: "ai", icon: "magic", path: ai_analysis_poll_path(id: poll.id),
                         hidden: !phase.feature?("general.public_ai_stats"), data: {})
      end

      list.clear if list.map(&:page) == ["vote"]
    end
  end

  def current?(link)
    link.page == current
  end

  private

    def on_poll_page?
      current.blank? || current == "vote"
    end

    def phase
      poll.projekt_phase
    end

    def hidden?(tab)
      poll_evaluation_admin?(poll) && !phase.evaluation_tab_publicly_visible?(tab)
    end

    # Only those who can flip the switch need the mark to follow it.
    def group(tab)
      tab if poll_evaluation_admin?(poll)
    end
end
