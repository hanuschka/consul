class AddShowRoundsToProjektPhaseEvaluationVisibilities < ActiveRecord::Migration[7.2]
  def change
    add_column :projekt_phase_evaluation_visibilities, :show_rounds, :boolean, default: false, null: false
  end
end
