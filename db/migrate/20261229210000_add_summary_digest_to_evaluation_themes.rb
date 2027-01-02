class AddSummaryDigestToEvaluationThemes < ActiveRecord::Migration[8.1]
  def change
    # Which statements the summary was written from; replaces the time, which
    # does not tell when a statement is gone.
    add_column :evaluation_themes, :summary_digest, :string
    remove_column :evaluation_themes, :summarized_at, :datetime
  end
end
