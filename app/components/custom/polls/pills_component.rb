# The pills in the head of a poll page: how long the poll still runs and, where the page
# says so, how many questions it has.
class Polls::PillsComponent < ApplicationComponent
  attr_reader :poll, :question_count

  def initialize(poll:, question_count: nil)
    @poll = poll
    @question_count = question_count.to_i
  end

  def render?
    any?
  end

  def any?
    !days_left.nil? || question_count.positive?
  end

  # Days until the phase ends; negative once it is over, nil where it has no end.
  def days_left
    return @days_left if defined?(@days_left)

    end_date = poll.projekt_phase&.end_date
    @days_left = end_date.present? ? (end_date.to_date - Date.current).to_i : nil
  end

  def run_time
    if days_left.positive?
      t("custom.polls.poll.days_left", count: days_left)
    elsif days_left.zero?
      t("custom.polls.poll.expires_today")
    else
      t("custom.polls.poll.expired")
    end
  end
end
