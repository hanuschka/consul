# A phase showed its automatic and its approved themes side by side when both
# were switched on. Visitors keep what they saw, but only one of the two.
class KeepOneVersionOfPublicThemes < ActiveRecord::Migration[8.1]
  def up
    ProjektPhaseEvaluationVisibility.reset_column_information

    ProjektPhaseEvaluationVisibility
      .where(show_themes: true, show_topic_clustering: true)
      .includes(:projekt_phase)
      .find_each do |visibility|
        phase = visibility.projekt_phase
        approved = phase.is_a?(ProjektPhase::CommentPhase) || phase.public_evaluation_themes?

        visibility.update_columns((approved ? :show_topic_clustering : :show_themes) => false)
      end
  end

  def down
  end
end
