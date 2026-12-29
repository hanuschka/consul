class AddEvaluationStatementsRestartToProjektPhases < ActiveRecord::Migration[8.1]
  def change
    # True while a run is going to replace the themes and has not done so yet.
    add_column :projekt_phases, :evaluation_statements_restart, :boolean, default: false, null: false
  end
end
