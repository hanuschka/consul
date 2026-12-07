# frozen_string_literal: true

class CoverVideos::PlayerComponent < ApplicationComponent
  POSTER_SIZE = [1750, 900].freeze

  attr_reader :resource

  def initialize(resource:)
    @resource = resource
  end

  def render?
    display.present?
  end

  def display
    @display ||= helpers.cover_video_display(resource)
  end

  def player?
    display == :player
  end

  def video_url
    polymorphic_path(cover_video.attachment)
  end

  def poster_url
    still_frame = cover_video.still_frame(resize_to_limit: POSTER_SIZE, format: "jpeg")
    polymorphic_path(still_frame) if still_frame
  end

  def note_icon
    display == :processing ? "fa-hourglass-half" : "fa-exclamation-triangle"
  end

  private

    def cover_video
      resource.cover_video
    end
end
