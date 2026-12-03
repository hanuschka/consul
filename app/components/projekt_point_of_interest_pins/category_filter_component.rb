class ProjektPointOfInterestPins::CategoryFilterComponent < ApplicationComponent
  delegate :toggle_element_in_array, to: :helpers

  def initialize(projekt_phase_id:)
    @projekt_phase = ProjektPhase.find(projekt_phase_id)
    @categories = @projekt_phase.projekt_point_of_interest_categories
  end

  def render?
    @categories.any?
  end

  def category_selected?(category)
    params[:category_ids].present? && params[:category_ids].include?(category.id.to_s)
  end

  # With nothing picked every category is on the map, so every chip shows its
  # colour; once some are picked, the others fade.
  def chip_state(category)
    params[:category_ids].blank? || category_selected?(category) ? "-active" : "-inactive"
  end

  def pin_count(category)
    @pin_counts ||= @projekt_phase.projekt_point_of_interest_pins
                                  .group(:projekt_point_of_interest_category_id).count
    @pin_counts.fetch(category.id, 0)
  end

  def link_path(category)
    selected_categories = params[:category_ids].to_a
    url_to_footer_tab(remote: true, extras: { keep_scroll: true },
                      category_ids: toggle_element_in_array(selected_categories, category.id.to_s))
  end

  def footer_tab_back_button_url(category)
    selected_categories = params[:category_ids].to_a

    if controller_name == "pages" &&
        !helpers.request.path.starts_with?("/projekts")

      url_to_footer_tab(category_ids: toggle_element_in_array(selected_categories, category.id.to_s))
    else
      "empty"
    end
  end
end
