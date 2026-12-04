# The state of a ballot while the vote runs: what is left, the share that is given and what is
# given, in the words of the way the budget is voted on. On a small screen it carries the way
# to the own votes (Budgets::Ballot::MineComponent in a sheet).
class Budgets::Ballot::StatusComponent < ApplicationComponent
  SHEET_ID = "ballot_sheet".freeze

  attr_reader :ballot, :heading

  def initialize(ballot, heading)
    @ballot = ballot
    @heading = heading
  end

  private

    def budget
      ballot.budget
    end

    # A budget is either spent as money or handed out as votes.
    def money?
      budget.voting_style == "knapsack"
    end

    def available
      @available ||= ballot.amount_available(heading).to_i
    end

    def spent
      @spent ||= ballot.amount_spent(heading).to_i
    end

    def limit
      @limit ||= ballot.amount_limit(heading).to_i
    end

    def free
      return words("complete.#{money? ? "money" : "votes"}") unless available.positive?

      if money?
        words("free.money", amount: budget.formatted_amount(available))
      else
        words("free.votes", count: available)
      end
    end

    def state
      if money?
        words("spent.money", spent: budget.formatted_number(spent), limit: budget.formatted_amount(limit))
      else
        words("spent.votes", spent: spent, count: limit)
      end
    end

    def percentage
      return 0 unless limit.positive?

      (100.0 * spent / limit).round.clamp(0, 100)
    end

    def chosen
      @chosen ||= ballot.lines.where(heading_id: heading.id).count
    end

    def words(key, **options)
      t("custom.budgets.ballot_status.#{key}", **options)
    end
end
