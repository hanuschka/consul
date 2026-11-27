class AddMitmachboxSectionsToProjektPhaseEvaluationVisibilities < ActiveRecord::Migration[6.1]
  def change
    add_column :projekt_phase_evaluation_visibilities, :show_channels, :boolean, default: false, null: false
    add_column :projekt_phase_evaluation_visibilities, :show_hours, :boolean, default: false, null: false
    add_column :projekt_phase_evaluation_visibilities, :show_languages, :boolean, default: false, null: false
    add_column :projekt_phase_evaluation_visibilities, :show_crosstabs, :boolean, default: false, null: false
  end
end
