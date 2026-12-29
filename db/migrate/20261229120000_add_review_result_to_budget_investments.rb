class AddReviewResultToBudgetInvestments < ActiveRecord::Migration[8.1]
  def change
    add_column :budget_investments, :review_result, :text
  end
end
