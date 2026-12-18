class CreatePollQuestionRows < ActiveRecord::Migration[7.2]
  def change
    create_table :poll_question_rows do |t|
      t.integer :question_id, null: false
      t.integer :given_order, null: false, default: 1
      t.timestamps
    end
    add_index :poll_question_rows, :question_id
    add_foreign_key :poll_question_rows, :poll_questions, column: :question_id

    create_table :poll_question_row_translations do |t|
      t.bigint :poll_question_row_id, null: false
      t.string :locale, null: false
      t.string :title
      t.timestamps
    end
    add_index :poll_question_row_translations, :poll_question_row_id
    add_index :poll_question_row_translations, :locale

    add_reference :poll_answers, :row, foreign_key: { to_table: :poll_question_rows }
    add_reference :poll_partial_results, :row, foreign_key: { to_table: :poll_question_rows }
    add_index :poll_answers, [:question_id, :author_id, :row_id, :question_answer_id],
              unique: true, where: "row_id IS NOT NULL", name: "index_poll_answers_unique_matrix_vote"
  end
end
