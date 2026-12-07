module CoverVideosHelper
  def cover_video_display(resource)
    return unless resource.respond_to?(:cover_video)

    cover_video = resource.cover_video
    return if cover_video.blank?
    return :player if cover_video.playable?
    return :processing if cover_video.processing?

    :failed if cover_video.failed? && current_user.present? && current_user == resource.author
  end
end
