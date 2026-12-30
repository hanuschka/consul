module BudgetInvestments
  # Adds reviewers and reviewer groups to several proposals at once. Existing assignments stay. Every
  # reviewer who gets something new is told in one email about all of it, instead of one per proposal.
  class AssignReviewers < ApplicationService
    def initialize(investments, valuators: [], valuator_groups: [])
      @investments = investments
      @valuators = valuators.to_a
      @valuator_groups = valuator_groups.to_a
    end

    # Returns the number of proposals that got a new reviewer or group.
    def call
      new_proposals = Hash.new { |hash, valuator| hash[valuator] = [] }
      changed = 0

      ApplicationRecord.transaction do
        locked_investments.each do |investment|
          told_before = told_valuators(investment)
          next unless assign(investment)

          changed += 1
          (chosen_reviewers - told_before).each { |valuator| new_proposals[valuator] << investment.id }
        end
      end

      new_proposals.each do |valuator, investment_ids|
        Mailer.new_valuator_assignments(valuator, investment_ids).deliver_later
      end

      changed
    end

    private

      # Two people assigning at the same time must not create the same assignment twice.
      def locked_investments
        Budget::Investment.where(id: @investments.map(&:id)).order(:id).lock
                          .preload(:valuators, valuator_groups: :valuators)
      end

      def told_valuators(investment)
        investment.valuators.to_a | investment.valuator_groups.flat_map(&:valuators)
      end

      def chosen_reviewers
        @chosen_reviewers ||= @valuators | @valuator_groups.flat_map(&:valuators)
      end

      def assign(investment)
        new_groups = @valuator_groups - investment.valuator_groups
        new_valuators = @valuators - investment.valuators

        new_groups.each do |group|
          Budget::ValuatorGroupAssignment.create!(investment: investment, valuator_group: group,
                                                  without_notice: true)
        end
        new_valuators.each do |valuator|
          Budget::ValuatorAssignment.create!(investment: investment, valuator: valuator, without_notice: true)
        end

        new_groups.any? || new_valuators.any?
      end
  end
end
