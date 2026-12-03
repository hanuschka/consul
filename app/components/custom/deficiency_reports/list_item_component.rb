# frozen_string_literal: true

class DeficiencyReports::ListItemComponent < ApplicationComponent
  include Resources::PlaceOnCard

  attr_reader :deficiency_report

  def initialize(deficiency_report:)
    @deficiency_report = deficiency_report
  end

  def component_attributes
    {
      resource: deficiency_report,
      title: deficiency_report.title,
      description: deficiency_report.description,
      url: helpers.deficiency_report_path(deficiency_report)
    }
  end

  def status
    deficiency_report.status
  end

  # The crop of the map a report shows where it has no photo.
  def map_image
    card_map_image(deficiency_report)
  end

  def map_marker
    card_marker_by_category(deficiency_report)
  end

  def subline
    link_to deficiency_reports_path(dr_categories: deficiency_report.category.id) do
      tag.i(
        class: "fas fa-#{deficiency_report.category.icon.presence || "circle"}",
        style: "color:#{deficiency_report.category.color};margin-right:0.5rem;"
      ) + deficiency_report.category.name
    end
  end
end
