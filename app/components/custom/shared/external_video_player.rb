class Shared::ExternalVideoPlayer < ApplicationComponent
  # preview: the video keeps a field of its own in the text of a redesigned page. Where the
  # instance asks for consent first, the field says whose video it is and loads it on a
  # click; nothing is asked of the provider before.
  def initialize(external_video_id: nil, video_platform: nil, width: nil, height: nil, url: nil, preview: false)
    @url = url
    @width = width
    @height = height
    @preview = preview
  end

  def preview?
    @preview
  end

  def two_click?
    Setting["extended_feature.gdpr.two_click_iframe_solution"].present?
  end

  def youtube_video?
    @url =~ /youtu*.*/
  end

  def vimeo_video?
    @url =~ /vimeo.*/
  end

  def allow_attribute
    if youtube_video?
      "accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
    elsif vimeo_video?
      "autoplay; fullscreen; picture-in-picture"
    end
  end

  def provider_name
    if youtube_video?
      "YouTube"
    elsif vimeo_video?
      "Vimeo"
    end
  end

  def name
    if provider_name
      t("custom.shared.external_video.from", provider: provider_name)
    else
      t("custom.shared.external_video.name")
    end
  end

  # The wrapper and the consent carry the classes custom/iframe_filter.js works with: it
  # leaves a frame alone that is wrapped already, and its button loads the frame.
  def field_classes
    two_click? ? "dt-video iframe-wrapper js-iframe-consent-wrapper" : "dt-video"
  end
end
