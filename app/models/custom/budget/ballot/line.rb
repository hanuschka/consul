load Rails.root.join("app", "models", "budget", "ballot", "line.rb")

class Budget::Ballot::Line < ApplicationRecord
  validate :check_line_weight, on: :create

  # Every result adds up the weights. Only voters who hand out points choose one, up to what
  # they have left; everywhere else a vote counts once.
  def check_line_weight
    return if investment.blank?

    most = ballot.budget.distributed_voting? ? ballot.amount_available(investment.heading) : 1

    errors.add(:line_weight, "is not available") unless line_weight.to_i.between?(1, most)
  end
end
