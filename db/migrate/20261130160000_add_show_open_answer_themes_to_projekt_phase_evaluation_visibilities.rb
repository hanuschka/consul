class AddShowOpenAnswerThemesToProjektPhaseEvaluationVisibilities < ActiveRecord::Migration[7.2]
  def change
    add_column :projekt_phase_evaluation_visibilities, :show_open_answer_themes, :boolean, default: false, null: false
  end
end
