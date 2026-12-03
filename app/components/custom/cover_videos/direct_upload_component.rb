class CoverVideos::DirectUploadComponent < ApplicationComponent
  ACCEPTED_EXTENSIONS = %w[mp4 mov webm m4v].freeze

  attr_reader :f

  def initialize(f, cover_videoable:)
    @f = f
    @cover_videoable = cover_videoable
  end

  private

    def cover_video
      f.object
    end

    def file_attached?
      cover_video.attachment.attached? && !cover_video.marked_for_destruction?
    end

    def file_name
      cover_video.attachment_file_name if file_attached?
    end

    def cached_attachment_value
      cover_video.cached_attachment if file_attached?
    end

    def destroy_value
      cover_video.marked_for_destruction? ? "1" : "0"
    end

    def wrapper_class
      class_name = "cover-video-upload js-cover-video-upload"
      class_name += " -file-set" if file_attached?
      class_name
    end

    def wrapper_data
      {
        max_file_size: CoverVideo.max_file_size.megabytes,
        accepted_types: CoverVideo.accepted_content_types.join(","),
        accepted_extensions: ACCEPTED_EXTENSIONS.join(","),
        size_error: full_error_message("in_between", min: "0 Bytes", max: "#{CoverVideo.max_file_size} MB"),
        type_error: full_error_message("wrong_content_type",
                                       accepted_content_types: CoverVideo.humanized_accepted_content_types),
        upload_error: t("cover_videos.form.upload_failed")
      }
    end

    def full_error_message(key, **options)
      CoverVideo.new.errors.full_message(:attachment, t("cover_videos.errors.messages.#{key}", **options))
    end

    def accept_attribute
      (ACCEPTED_EXTENSIONS.map { |extension| ".#{extension}" } + CoverVideo.accepted_content_types).join(",")
    end

    def direct_upload_path
      direct_uploads_path(
        "direct_upload[resource_type]": @cover_videoable.class.name,
        "direct_upload[resource_id]": @cover_videoable.id,
        "direct_upload[resource_relation]": "cover_video"
      )
    end

    def errors_id
      [f.object_name, I18n.locale, "errors"].join(" ").parameterize(separator: "_")
    end
end
