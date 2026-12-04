# frozen_string_literal: true

# The frame of a detail page, the same for proposals, budget investments, ideas and
# deficiency reports: a row with the way back and the words of the phase above, then the
# column of the entry (its sheet, the comments) beside the side column
# (ResourcePage::AsideComponent).
class ResourcePage::DetailComponent < ApplicationComponent
  # The way back and the words of the phase or module above the entry.
  renders_one :intro
  renders_one :aside, ResourcePage::AsideComponent

  attr_reader :resource, :html_class

  # html_class: what a module adds to the frame, for the rules it keeps of its own
  def initialize(resource:, html_class: nil)
    @resource = resource
    @html_class = html_class
  end
end
