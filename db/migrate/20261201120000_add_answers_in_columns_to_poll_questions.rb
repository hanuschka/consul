class AddAnswersInColumnsToPollQuestions < ActiveRecord::Migration[7.2]
  def change
    add_column :poll_questions, :answers_in_columns, :boolean, default: false, null: false
  end
end
