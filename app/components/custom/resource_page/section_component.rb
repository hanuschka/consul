# frozen_string_literal: true

# A section of the sheet of a detail page below its text, divided from it by a line: the
# background of a Vorhaben, where it stands, how citizens take part. Next to the heading a
# short note may stand (when the section was last brought up to date).
class ResourcePage::SectionComponent < ApplicationComponent
  renders_one :note

  attr_reader :title, :html_class, :id

  def initialize(title:, html_class: nil, heading_level: 2, id: nil)
    @title = title
    @html_class = html_class
    @heading_level = heading_level
    @id = id
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def heading_id
    @heading_id ||= "dt-detail-section-#{SecureRandom.hex(4)}"
  end

  def classes
    ["dt-detail-section", html_class].compact
  end
end
