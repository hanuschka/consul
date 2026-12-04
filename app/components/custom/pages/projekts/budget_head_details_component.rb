class Pages::Projekts::BudgetHeadDetailsComponent < ApplicationComponent
  # Once the vote is over, the money is no longer waiting to be given.
  VOTE_OVER = %w[reviewing_ballots finished].freeze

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
      number = steps.index(current)
      return current.name if number.nil? || steps.size < 2

      t("custom.budgets.phase_head.step", number: number + 1, total: steps.size, name: current.name)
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

    # While a vote by votes runs, the votes of each voter say more than the money.
    def vote_by_votes?
      budget.current_phase.kind == "balloting" && budget.voting_style.in?(%w[approval distributed]) &&
        budget.heading&.max_ballot_lines.to_i.positive?
    end

    def votes
      t("custom.budgets.phase_head.votes.#{budget.voting_style}", count: budget.heading.max_ballot_lines)
    end
end
