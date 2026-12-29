# frozen_string_literal: true

# The category of an entry in a module without projects (ideas, deficiency reports): the
# line above the title on the card and on the detail page. A report links to the list of
# its category, with the symbol and the colour the category has on the map.
class Resources::CategoryComponent < ApplicationComponent
  attr_reader :resource

  def initialize(resource:)
    @resource = resource
  end

  def render?
    category.present?
  end

  def call
    return ERB::Util.html_escape(category.name) unless resource.is_a?(DeficiencyReport)

    link_to deficiency_reports_path(dr_categories: category.id) do
      tag.i(class: "fas fa-#{category.icon.presence || "circle"} dt-category-icon",
            style: "color:#{category.color}", aria: { hidden: true }) + category.name
    end
  end

  private

    def category
      resource.try(:category)
    end
end
