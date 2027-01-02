class AddEditableByValuatorsToBudgetAssignmentFields < ActiveRecord::Migration[7.2]
  def change
    add_column :budget_assignment_fields, :editable_by_valuators, :boolean, default: false, null: false
  end
end
