class CreateBudgetAssignmentFields < ActiveRecord::Migration[8.1]
  def change
    create_table :budget_assignment_fields do |t|
      t.references :budget, type: :integer, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false

      t.timestamps
    end

    create_table :budget_assignment_values do |t|
      t.references :field, null: false,
                           foreign_key: { to_table: :budget_assignment_fields, on_delete: :cascade }
      t.string :name, null: false

      t.timestamps
    end

    create_table :budget_field_assignments do |t|
      t.references :investment, type: :integer, null: false, index: false,
                                foreign_key: { to_table: :budget_investments, on_delete: :cascade }
      t.references :field, null: false,
                           foreign_key: { to_table: :budget_assignment_fields, on_delete: :cascade }
      t.references :value, null: false,
                           foreign_key: { to_table: :budget_assignment_values, on_delete: :cascade }

      t.timestamps

      t.index [:investment_id, :field_id], unique: true
    end
  end
end
