# The result of a budget on the projekt page (decided 04.12.2026): one line with what is spent
# and how many won, the winners ranked in one card, the others folded away with the reason why
# each did not win. The winners are the ones the budget marked; the reason replays the rule that
# marked them: the most voted first, each one while it fits into what is left.
# Decision and texts: product-management/consul/design/galerie/buergerhaushalt.
class Budgets::Results::ListComponent < ApplicationComponent
  attr_reader :budget, :heading, :investments

  # investments: the selected proposals of the heading, the most voted first (Budget::Result#investments)
  def initialize(budget, heading, investments)
    @budget = budget
    @heading = heading
    @investments = investments
  end

  private

    def compatible
      @compatible ||= investments.compatible.to_a
    end

    def incompatible
      @incompatible ||= investments.incompatible.to_a
    end

    def winners
      @winners ||= compatible.select(&:winner?)
    end

    # The others with the reason each did not win, in the order of their votes.
    def others
      @others ||= begin
        left = heading.price.to_i

        losers = compatible.filter_map do |investment|
          if investment.winner?
            left -= investment.price.to_i
            nil
          else
            [investment, reason_for(investment, left)]
          end
        end

        losers + incompatible.map { |investment| [investment, words("reason.incompatible")] }
      end
    end

    def reason_for(investment, left)
      if budget.show_money? && investment.price.to_i > left
        words("reason.money", rest: budget.formatted_amount(left))
      else
        words("reason.votes")
      end
    end

    def money?
      budget.show_money?
    end

    def shares?
      budget.show_percentage_values_only?
    end

    def spent
      winners.sum { |investment| investment.price.to_i }
    end

    def spent_text
      words("spent", spent: budget.formatted_number(spent), total: budget.formatted_amount(heading.price.to_i))
    end

    def spent_width
      width(spent, heading.price.to_i)
    end

    def votes_of(investment)
      @votes ||= {}
      @votes[investment.id] ||= investment.total_ballot_votes.to_i
    end

    def votes_text(investment)
      if shares?
        words("share", share: helpers.number_with_precision(investment.total_ballot_votes_percentage,
                                                            precision: 0))
      else
        words("votes", count: votes_of(investment))
      end
    end

    def figures_text(investment)
      [votes_text(investment), (budget.formatted_amount(investment.price.to_i) if money?)].compact.join(" · ")
    end

    def vote_width(investment)
      width(votes_of(investment), most_votes)
    end

    def most_votes
      @most_votes ||= (compatible + incompatible).map { |investment| votes_of(investment) }.max.to_i
    end

    def cast
      heading.total_ballot_votes.to_i
    end

    def width(part, whole)
      return 0 unless whole.positive?

      [(part.to_f / whole * 100).round(2), 100].min
    end

    def stats_link?(investment)
      !shares? && can?(:read_stats, investment)
    end

    def words(key, **options)
      t("custom.budgets.results.#{key}", **options)
    end
end
