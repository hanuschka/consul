class AddMatrixToPollQuestions < ActiveRecord::Migration[7.2]
  def change
    add_column :poll_questions, :matrix, :boolean, default: false, null: false
  end
end
