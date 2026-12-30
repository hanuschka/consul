load Rails.root.join("app", "helpers", "link_list_helper.rb")

module LinkListHelper
  def link_list_sdg_goals(*links, **options)
    return "" if links.select(&:present?).empty?

    tag.ul(**options) do
      safe_join(links.select(&:present?).map do |text, url, current_or_options = false, **link_options|
        if current_or_options.is_a?(Hash)
          link_options = current_or_options
        else
          link_options ||= {}
        end

        goal_code = link_options[:data].present? ? link_options[:data][:code] : nil

        active_class = highlight_sdg_chip(goal_code) ? 'selected-goal' : 'unselected-goal'

        js_class = goal_code.class.name == "Integer" ? "js-sdg-custom-goal-filter" : "js-sdg-custom-target-filter"

        # Says which chips narrow the list. Without a choice every chip shows in colour.
        link_options[:"aria-current"] = "true" if chosen_sdg_chip?(goal_code)

        tag.li(class: "#{js_class} #{active_class}") do
          link_to( text, "#", link_options)
        end
      end, "\n")
    end
  end

  def chosen_sdg_chip?(goal_code)
    if goal_code.is_a?(Integer)
      @filtered_goals.present? && @filtered_goals.include?(goal_code)
    else
      @filtered_targets.present? && @filtered_targets == goal_code
    end
  end

  def highlight_sdg_chip(goal_code)
    if goal_code.class.name == "String"
      ( @filtered_goals.nil? && @filtered_target.nil? ) ||
        @filtered_target == goal_code ||
        @filtered_goals.include?(goal_code.split('.')[0].to_i)
    elsif goal_code.class.name == "Integer"
      @filtered_goals.nil? || @filtered_goals.include?(goal_code)
    end
  end
end
