class RemoveMatrixFromPollQuestions < ActiveRecord::Migration[7.2]
  def change
    remove_column :poll_questions, :matrix, :boolean, default: false, null: false
  end
end
