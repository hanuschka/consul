class AddRejectionEmailSentAtToBudgetInvestments < ActiveRecord::Migration[8.1]
  def change
    add_column :budget_investments, :rejection_email_sent_at, :datetime
  end
end
