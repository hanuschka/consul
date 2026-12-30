class CreateEvaluationStatements < ActiveRecord::Migration[8.1]
  def change
    create_table :evaluation_sources do |t|
      t.references :projekt_phase, null: false, foreign_key: { on_delete: :cascade }
      t.references :source, polymorphic: true, null: false, index: false
      # Empty instead of null: null values are never equal in a unique index.
      t.string :field_key, null: false, default: ""
      t.references :poll_question, type: :integer, foreign_key: { on_delete: :cascade }
      t.string :text_digest
      t.string :status, null: false, default: "pending"
      t.datetime :analysed_at

      t.timestamps

      t.index [:source_type, :source_id, :field_key], unique: true
    end

    create_table :evaluation_themes do |t|
      t.references :projekt_phase, null: false, foreign_key: { on_delete: :cascade }
      t.references :poll_question, type: :integer, foreign_key: { on_delete: :cascade }
      t.references :formular_field, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false, default: 0
      t.string :title, null: false
      t.text :summary
      t.string :origin, null: false, default: "ai"
      t.datetime :edited_at
      t.datetime :approved_at
      t.references :approved_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.text :response
      t.datetime :response_published_at
      t.references :response_author, foreign_key: { to_table: :users, on_delete: :nullify }

      t.timestamps
    end

    create_table :evaluation_statements do |t|
      t.references :evaluation_source, null: false, foreign_key: { on_delete: :cascade }
      t.references :evaluation_theme, foreign_key: { on_delete: :nullify }
      t.integer :start_pos, null: false
      t.integer :end_pos, null: false
      t.string :label, null: false
      t.string :kind, null: false
      t.string :origin, null: false, default: "ai"
      t.datetime :edited_at
      t.datetime :dismissed_at

      t.timestamps
    end

    change_table :projekt_phases, bulk: true do |t|
      t.string :evaluation_statements_status
      t.string :evaluation_statements_run
      t.datetime :evaluation_statements_active_at
      t.datetime :evaluation_statements_finished_at
    end
  end
end
