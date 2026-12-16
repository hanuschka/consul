class Proposals::DashboardProgressChartComponent < ApplicationComponent
  GROUP_BY_OPTIONS = %w[week month].freeze
  ANCHOR = "dt-dashboard-chart".freeze

  attr_reader :proposal
  delegate :custom_votes_for_proposal_success, to: :helpers

  def initialize(proposal)
    @proposal = proposal
  end

  def render?
    @proposal.published?
  end

  # The spans the chart can add up over: each loads the page again and stays at the chart.
  def spans
    [
      { text: t("dashboard.progress.group_by_date"), group_by: nil },
      { text: t("dashboard.progress.group_by_week"), group_by: "week" },
      { text: t("dashboard.progress.group_by_month"), group_by: "month" }
    ].map do |span|
      span.merge(
        url: progress_proposal_dashboard_path(proposal, group_by: span[:group_by], anchor: ANCHOR),
        current: span[:group_by] == group_by
      )
    end
  end

  private

    def group_by
      params[:group_by].presence_in(GROUP_BY_OPTIONS)
    end
end
