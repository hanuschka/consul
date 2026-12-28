# frozen_string_literal: true

# The head of every page of the dashboard an author has for an entry: the way back, the
# heading, what the page is for (the block) and one slim row that names the entry and
# leads to it (Proposals::DashboardEntryComponent).
#
# back: where the way back leads. :entry from the start page, :dashboard from the pages
#   below it, :notifications and :polls from their forms.
# entry: false leaves the row of the entry out. The start page does so: its head stands
#   above both columns and the row opens the main column, level with the side column.
class Proposals::DashboardHeadComponent < ApplicationComponent
  BACK = %i[entry dashboard notifications polls].freeze

  attr_reader :proposal, :title

  delegate :back_link_to, to: :helpers

  def initialize(proposal:, title:, back: :dashboard, entry: true)
    @proposal = proposal
    @title = title
    @back = BACK.include?(back) ? back : :dashboard
    @entry = entry
  end

  def entry?
    @entry
  end

  def back_url
    case @back
    when :entry then proposal_path(proposal)
    when :notifications then messages_proposal_dashboard_path(proposal)
    when :polls then proposal_dashboard_polls_path(proposal)
    else proposal_dashboard_path(proposal)
    end
  end

  def back_text
    t("custom.proposals.dashboard.back_to_#{@back}")
  end
end
