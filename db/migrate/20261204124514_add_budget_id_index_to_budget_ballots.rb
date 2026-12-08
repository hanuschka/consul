class AddBudgetIdIndexToBudgetBallots < ActiveRecord::Migration[7.2]
  def change
    add_index :budget_ballots, :budget_id, if_not_exists: true
  end
end
