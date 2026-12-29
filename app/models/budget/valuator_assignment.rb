class Budget
  class ValuatorAssignment < ApplicationRecord
    belongs_to :valuator, counter_cache: :budget_investments_count
    belongs_to :investment, counter_cache: true

    # Set when the caller tells the valuator itself, see BudgetInvestments::AssignReviewers.
    attr_accessor :without_notice

    after_create :notify_valuator, unless: -> { without_notice || assigned_through_group? }

    private

      # The notice to the group already reached them.
      def assigned_through_group?
        ValuatorGroupAssignment.exists?(investment_id: investment_id,
                                        valuator_group_id: valuator.valuator_group_id)
      end

      def notify_valuator
        Mailer.new_valuator_assignment(self).deliver_later
      end
  end
end
