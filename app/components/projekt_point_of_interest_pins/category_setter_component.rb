class ProjektPointOfInterestPins::CategorySetterComponent < ApplicationComponent
  delegate :toggle_element_in_array, to: :helpers

  def initialize(projekt_phase:, selected_id: nil)
    @projekt_phase = projekt_phase
    @categories = @projekt_phase.active_projekt_point_of_interest_categories.with_attached_icon_image
    @selected_id = selected_id
  end

  private

    attr_reader :categories

    # The category the form opens with: the one picked before the form was shown
    # again, otherwise the first one.
    def selected_category
      @selected_category ||= categories.find { |category| category.id == @selected_id.to_i } ||
                             categories.first
    end

    def icon_unicode_for(category)
      AwesomeIcon.find_by(name: category.icon)&.unicode
    end

    def image_icon_url(category)
      category.icon_image_path
    end
end
