# The buttons above the list and the map of a phase with places (decided 09.12.2026,
# galerie/ort-von-interesse): "Alle" first, then one button per category with its symbol,
# its name and its number of places. A pressed button carries the colour of its category
# and a check mark. Several can be pressed at once; "Alle" lifts the choice.
class ProjektPointOfInterestPins::CategoryFilterComponent < ApplicationComponent
  delegate :toggle_element_in_array, to: :helpers

  TEXTS = "custom.projekt_point_of_interest_pins.filter".freeze

  def initialize(projekt_phase_id:)
    @projekt_phase = ProjektPhase.find(projekt_phase_id)
    @categories = @projekt_phase.projekt_point_of_interest_categories
  end

  def render?
    @categories.any?
  end

  def any_selected?
    selected_ids.any?
  end

  def category_selected?(category)
    selected_ids.include?(category.id.to_s)
  end

  # With nothing picked every category is on the map; once some are picked, the others
  # step back.
  def chip_state(category)
    !any_selected? || category_selected?(category) ? "-active" : "-inactive"
  end

  def pin_count(category)
    pin_counts.fetch(category.id, 0)
  end

  def total_count
    pin_counts.values.sum
  end

  def link_path(category)
    url_to_footer_tab(remote: true, extras: { keep_scroll: true }, category_ids: toggled_ids(category))
  end

  def all_path
    url_to_footer_tab(remote: true, extras: { keep_scroll: true }, category_ids: [])
  end

  def footer_tab_back_button_url(category)
    back_url(toggled_ids(category))
  end

  def all_back_url
    back_url([])
  end

  def text(key, **options)
    t("#{TEXTS}.#{key}", **options)
  end

  private

    def selected_ids
      Array(params[:category_ids]).compact_blank.map(&:to_s)
    end

    def toggled_ids(category)
      toggle_element_in_array(selected_ids, category.id.to_s)
    end

    def pin_counts
      @pin_counts ||= @projekt_phase.projekt_point_of_interest_pins
                                    .group(:projekt_point_of_interest_category_id).count
    end

    def back_url(category_ids)
      if controller_name == "pages" && !helpers.request.path.starts_with?("/projekts")
        url_to_footer_tab(category_ids: category_ids)
      else
        "empty"
      end
    end
end
