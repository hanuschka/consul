class AddSavedDraftsToProposalsAndInvestments < ActiveRecord::Migration[7.2]
  def change
    add_column :proposals, :saved_as_draft_at, :datetime
    add_column :proposals, :draft_reminder_sent_at, :datetime

    add_column :budget_investments, :saved_as_draft_at, :datetime
    add_column :budget_investments, :draft_reminder_sent_at, :datetime
  end
end
