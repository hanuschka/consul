# The own votes of a ballot: what is chosen, what each choice is worth and the way to take it
# back. It carries no ids, because a page shows it twice: in the side column and, on a small
# screen, in a sheet.
class Budgets::Ballot::MineComponent < ApplicationComponent
  attr_reader :ballot, :heading, :investment_ids

  # investment_ids: the cards of the list the answer redraws once a vote is taken back
  def initialize(ballot, heading, investment_ids: [])
    @ballot = ballot
    @heading = heading
    @investment_ids = Array(investment_ids)
  end

  private

    def budget
      ballot.budget
    end

    def lines
      @lines ||= ballot.lines.where(heading_id: heading.id).includes(:investment).order(:id)
                       .select(&:investment)
    end

    # A choice is worth its price where money is spent, and its votes everywhere else.
    def worth(line)
      if budget.voting_style == "knapsack"
        line.investment.formatted_price
      else
        words("weight", count: budget.distributed_voting? ? line.line_weight.to_i : 1)
      end
    end

    # What the choices add up to, below them like the sum of a receipt.
    def sum
      spent = ballot.amount_spent(heading).to_i

      if budget.voting_style == "knapsack"
        budget.formatted_amount(spent)
      else
        words("sum_votes", spent: spent, count: ballot.amount_limit(heading).to_i)
      end
    end

    # The button ends no vote, it only opens the confirmation (Budgets::Ballot::FinishedComponent).
    def finish_button?
      lines.any? && Budgets::Ballot::FinishedComponent.offered?(budget)
    end

    # The same rule as the vote itself: whoever may no longer vote cannot take a vote back,
    # unless only money or votes have run out.
    def removable?(line)
      investment = line.investment
      reason = investment.reason_for_not_being_ballotable_by(ballot.user, ballot)

      reason.blank? || investment.permission_problem_keys_allowing_ballot_line_deletion.include?(reason)
    end

    # card travels with the request, so the answer keeps the look of every card it redraws;
    # mine tells the answer that the vote was taken back here, so the focus stays in the card.
    def remove_path(line)
      budget_ballot_line_path(id: line.investment_id,
                              budget_id: budget.id,
                              investments_ids: investment_ids,
                              offline_user_id: params[:offline_user_id],
                              filter: params[:filter],
                              projekt_phase_id: params[:projekt_phase_id],
                              card: true,
                              mine: true)
    end

    # The last day on which the choice can still change.
    def last_day
      ends_at = budget.current_phase&.ends_at
      return if ends_at.blank?

      l((ends_at - 1.second).to_date, format: :long)
    end

    def words(key, **options)
      t("custom.budgets.ballot_status.mine.#{key}", **options)
    end
end
