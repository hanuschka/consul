# frozen_string_literal: true

# A poll an author made for an entry, as a row of the dashboard: its title, when it runs,
# how many answers it has, and what the author may do with it. The list of all polls
# (Polls::ListItemComponent) reads the dates of the phase; a poll of an author has its own.
class Proposals::DashboardPollComponent < ApplicationComponent
  attr_reader :poll, :proposal

  def initialize(poll:, proposal:)
    @poll = poll
    @proposal = proposal
  end

  # As before: a poll may be changed until the day it starts, afterwards it shows results.
  def editable?
    poll.starts_at.blank? || poll.starts_at.to_date >= Date.current
  end

  def period
    return if poll.starts_at.blank? || poll.ends_at.blank?

    t("custom.proposals.dashboard.polls.period",
      from: l(poll.starts_at, format: :date_only), to: l(poll.ends_at, format: :date_only))
  end

  def answers
    t("dashboard.polls.poll.responses", count: poll.answer_count)
  end

  def results_field_id
    dom_id(poll, :results_enabled)
  end
end
