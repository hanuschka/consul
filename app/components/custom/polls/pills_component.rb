# The pills in the head of a poll page: how long the poll still runs and, where the page
# says so, how many questions it has. They are the shared pills of the cards and sheets
# (Resources::PillsComponent, whose template and look it uses); this class only says
# which pills a poll has.
class Polls::PillsComponent < Resources::PillsComponent
  attr_reader :question_count

  def initialize(poll:, question_count: nil)
    @question_count = question_count.to_i
    super(resource: poll)
  end

  def pills
    @pills ||= [run_time_pill, question_count_pill].compact
  end

  # Days until the phase ends; negative once it is over, nil where it has no end.
  def days_left
    return @days_left if defined?(@days_left)

    end_date = resource.projekt_phase&.end_date
    @days_left = end_date.present? ? (end_date.to_date - Date.current).to_i : nil
  end

  private

    # The clock of the card in the list; a poll that is over says so without it.
    def run_time_pill
      return if days_left.nil?

      if days_left.positive?
        Pill.new(kind: :status, key: "custom.polls.poll.days_left", options: { count: days_left },
                 icon: "far fa-clock")
      elsif days_left.zero?
        Pill.new(kind: :status, key: "custom.polls.poll.expires_today", icon: "far fa-clock")
      else
        Pill.new(kind: :status, key: "custom.polls.poll.expired")
      end
    end

    def question_count_pill
      return unless question_count.positive?

      Pill.new(kind: :status, key: "custom.polls.detail.question_count", options: { count: question_count })
    end
end
