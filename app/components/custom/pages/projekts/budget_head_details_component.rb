class Pages::Projekts::BudgetHeadDetailsComponent < ApplicationComponent
  # Once the vote is over, the money is no longer waiting to be given.
  VOTE_OVER = %w[reviewing_ballots finished].freeze
  # The steps in which nobody can take part; the head says what happens meanwhile.
  QUIET = %w[reviewing valuating publishing_prices reviewing_ballots].freeze

  DATE_FORMAT = "%d. %B %Y".freeze

  attr_reader :budget

  # What a budget adds to the head of its phase: the step it is in and the money it has to give.
  def initialize(budget)
    @budget = budget
  end

  def render?
    budget.present? && budget.current_phase.present?
  end

  private

    def step
      current = budget.current_phase
      return starts(current) if budget.not_started?

      number = steps.index(current)
      return current.name if number.nil? || steps.size < 2

      t("custom.budgets.phase_head.step", number: number + 1, total: steps.size, name: current.name)
    end

    # Before the budget begins no step runs: the head says when the first one does.
    def starts(phase)
      t("custom.budgets.phase_head.starts", date: phase.start_label(format: DATE_FORMAT),
                                            name: phase.name)
    end

    def steps
      @steps ||= budget.published_phases.to_a
    end

    def amount
      return votes if vote_by_votes?

      heading = budget.heading
      return unless budget.show_money? && heading.present? && heading.price.to_i.positive?

      key = VOTE_OVER.include?(budget.current_phase.kind) ? "amount_total" : "amount"
      t("custom.budgets.phase_head.#{key}", amount: budget.formatted_heading_price(heading))
    end

    # What happens while nobody can take part: the summary of the phase, otherwise a sentence
    # of its kind, and when the next step begins.
    def note
      current = budget.current_phase
      return if budget.not_started? || !QUIET.include?(current.kind)

      [what_happens(current), next_step(current)].compact_blank.join(" ").presence
    end

    def what_happens(phase)
      helpers.strip_tags(phase.summary.to_s).squish.presence ||
        t("custom.budgets.phase_head.note.#{phase.kind}")
    end

    def next_step(phase)
      index = steps.index(phase)
      following = steps[index + 1] if index
      return if following.nil? || following.starts_at.blank? || following.starts_at <= Time.current

      t("custom.budgets.phase_head.next", name: following.name,
                                          date: following.start_label(format: DATE_FORMAT))
    end

    # While a vote by votes runs, the votes of each voter say more than the money.
    def vote_by_votes?
      budget.current_phase.kind == "balloting" && budget.voting_style.in?(%w[approval distributed]) &&
        budget.heading&.max_ballot_lines.to_i.positive?
    end

    def votes
      t("custom.budgets.phase_head.votes.#{budget.voting_style}", count: budget.heading.max_ballot_lines)
    end
end
