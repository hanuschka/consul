class Budget
  class ValuatorGroupAssignment < ApplicationRecord
    belongs_to :valuator_group, counter_cache: :budget_investments_count
    belongs_to :investment, counter_cache: true

    # Set when the caller tells the members itself, see BudgetInvestments::AssignReviewers.
    attr_accessor :without_notice

    after_create :notify_members, unless: :without_notice

    private

      # Members who are also assigned individually were told then.
      def notify_members
        assigned_ids = ValuatorAssignment.where(investment_id: investment_id).select(:valuator_id)

        valuator_group.valuators.where.not(id: assigned_ids).find_each do |valuator|
          Mailer.new_valuator_assignment(self, valuator).deliver_later
        end
      end
  end
end
