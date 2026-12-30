class AddGroupingToEvaluationStatements < ActiveRecord::Migration[8.1]
  def change
    # Set when a statement got its theme, or was left without one on purpose.
    add_column :evaluation_statements, :assigned_at, :datetime
    add_column :evaluation_themes, :summarized_at, :datetime
  end
end
