# frozen_string_literal: true

# The categories of a phase as a choice of one in the form for a place (decided 09.12.2026,
# galerie/ort-von-interesse): one tile per category with its symbol in its colour. Nothing
# is chosen beforehand. The chosen category is sent with the form and gives the marker on
# the map its look (js-map-change-feature-style, App.Map).
class ProjektPointOfInterestPins::CategoryTilesComponent < ApplicationComponent
  FIELD = "projekt_point_of_interest_pin[projekt_point_of_interest_category_id]"

  attr_reader :categories

  def initialize(categories:, selected_id: nil, labelled_by: nil, described_by: nil, invalid: false)
    @categories = categories.with_attached_icon_image.to_a
    @selected_id = selected_id
    @labelled_by = labelled_by
    @described_by = described_by
    @invalid = invalid
  end

  def render?
    categories.any?
  end

  def group_attributes
    {
      class: "dt-place-tiles",
      role: "radiogroup",
      aria: { labelledby: @labelled_by, describedby: @described_by, required: true, invalid: (true if @invalid) }
    }
  end

  def selected?(category)
    category.id == @selected_id
  end

  def input_id(category)
    "dt-place-category-#{category.id}"
  end

  def style_data(category)
    {
      feature_color: category.color,
      feature_icon_name: category.icon,
      feature_icon_unicode: icon_unicodes[category.icon],
      feature_icon_url: image_icon_url(category),
      feature_category_name: category.name
    }
  end

  def image_icon_url(category)
    helpers.url_for(category.icon_image) if category.icon_image.attached?
  end

  private

    def icon_unicodes
      @icon_unicodes ||= AwesomeIcon.where(name: categories.map(&:icon).uniq).pluck(:name, :unicode).to_h
    end
end
