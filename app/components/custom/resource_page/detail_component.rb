# frozen_string_literal: true

# The frame of a detail page, the same for proposals, budget investments, ideas and
# deficiency reports: a row with the way back and the words of the phase above, then the
# column of the entry (its sheet, the comments) beside the side column
# (ResourcePage::AsideComponent).
class ResourcePage::DetailComponent < ApplicationComponent
  # The way back and the words of the phase or module above the entry.
  renders_one :intro
  renders_one :aside, ResourcePage::AsideComponent

  attr_reader :resource

  def initialize(resource:)
    @resource = resource
  end
end
