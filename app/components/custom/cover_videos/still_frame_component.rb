# frozen_string_literal: true

class CoverVideos::StillFrameComponent < ApplicationComponent
  def initialize(image_url:, image_url_2x:, resource:)
    @image_url = image_url
    @image_url_2x = image_url_2x
    @resource = resource
  end

  def alt_text
    "#{@resource.class.model_name.human}: #{@resource.title}"
  end
end
