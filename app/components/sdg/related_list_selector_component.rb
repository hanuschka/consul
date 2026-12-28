class SDG::RelatedListSelectorComponent < ApplicationComponent
  attr_reader :f

  def initialize(form)
    @f = form
  end

  def sdg_related_suggestions
    goals_and_targets.map { |goal_or_target| suggestion_tag_for(goal_or_target) }
  end

  def goals_and_targets
    goals.map do |goal|
      global_and_local_targets = goal.targets + goal.local_targets
      [goal, global_and_local_targets.sort]
    end.flatten
  end

  def suggestion_tag_for(goal_or_target)
    {
      tag: without_markup(goal_or_target.code_and_title.gsub(",", "")),
      display_text: text_for(goal_or_target),
      title: without_markup(goal_or_target.long_title),
      value: goal_or_target.display_code
    }
  end

  def render?
    SDG::ProcessEnabled.new(f.object).enabled?
  end

  private

    def goals
      SDG::Goal.active.sorted.with_presentation
    end

    def goal_field(checkbox_form)
      goal = checkbox_form.object

      checkbox_form.check_box(data: { code: goal.display_code }) +
        checkbox_form.label(data: { 'sdg-goal-id': goal.id }) { render(SDG::Goals::IconComponent.new(goal)) }
    end

    def text_for(goal_or_target)
      if goal_or_target.class.name == "SDG::Goal"
        goal_identifier(goal_or_target)
      else
        goal_or_target.code
      end
    end

    def goal_identifier(goal)
      return without_markup(goal.code_and_title) if goal.own?

      t("sdg.related_list_selector.goal_identifier", code: goal.code)
    end

    # The selector script inserts these texts as HTML, and own titles are free text.
    def without_markup(text)
      text.to_s.delete("<>")
    end

    def relatable_name
      f.object.model_name.human.downcase
    end
end
