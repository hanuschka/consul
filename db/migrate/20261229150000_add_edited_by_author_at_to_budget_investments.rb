class AddEditedByAuthorAtToBudgetInvestments < ActiveRecord::Migration[8.1]
  def change
    add_column :budget_investments, :edited_by_author_at, :datetime
  end
end
