# frozen_string_literal: true

# One milestone on the timeline: a dot on the line, beside it a card with the date, the
# status as a small label, picture, text and documents. A milestone whose date lies ahead
# is planned: an empty dot and the label saying so.
class Shared::MilestoneItemComponent < ApplicationComponent
  attr_reader :milestone

  def initialize(milestone:)
    @milestone = milestone
  end

  # The date of the backend decides, also where a free text ("Frühjahr 2027") is shown.
  def planned?
    milestone.publication_date.present? && milestone.publication_date.to_date > Date.current
  end

  def date_text
    return milestone.custom_date if milestone.custom_date.present?

    l(milestone.publication_date, format: :new_date_with_year) if milestone.publication_date.present?
  end

  def status_name
    milestone.status&.name.presence
  end

  def description
    @description ||= AdminWYSIWYGSanitizer.new.sanitize(milestone.description.to_s)
  end

  # An editor left empty still stores a paragraph.
  def description?
    strip_tags(description).gsub(/&nbsp;|[[:space:]]/, "").present? || description.match?(/<(img|iframe|video)\b/)
  end
end
