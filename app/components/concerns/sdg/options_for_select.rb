module SDG::OptionsForSelect
  extend ActiveSupport::Concern

  def goal_options(selected_code = nil)
    goals = SDG::Goal.active.sorted.with_presentation

    options_from_collection_for_select(goals, :code, :code_and_title, selected_code)
  end

  def target_options(selected_code = nil)
    targets = SDG::Target.active + SDG::LocalTarget.active

    options_from_collection_for_select(targets.sort, :code, :code_and_title, selected_code)
  end
end
