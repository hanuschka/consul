# Renumbered from 20261129120000, which CON-3509 (add_location_type_to_offers)
# also uses. A database that ran this migration under the old number already
# has the column, so it is only added when missing.
class AddShowRoundsToProjektPhaseEvaluationVisibilities < ActiveRecord::Migration[7.2]
  def up
    return if column_exists?(:projekt_phase_evaluation_visibilities, :show_rounds)

    add_column :projekt_phase_evaluation_visibilities, :show_rounds, :boolean, default: false, null: false
  end

  def down
    remove_column :projekt_phase_evaluation_visibilities, :show_rounds
  end
end
