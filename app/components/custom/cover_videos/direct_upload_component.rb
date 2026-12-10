class CoverVideos::DirectUploadComponent < ApplicationComponent
  ACCEPTED_EXTENSIONS = %w[mp4 mov webm m4v].freeze
  STILL_FRAME_SIZE = [600, 338].freeze

  attr_reader :f, :label_id

  def initialize(f, cover_videoable:, label_id: nil)
    @f = f
    @cover_videoable = cover_videoable
    @label_id = label_id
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

    # A video that is saved and processed shows its still frame in the card;
    # one that is still being processed shows the play mark on the dark frame.
    def still_frame
      return unless file_attached? && cover_video.persisted? && !cover_video.attachment_changes.key?("attachment")

      cover_video.still_frame(resize_to_fill: STILL_FRAME_SIZE, format: "jpeg")
    end

    def file_note
      return unless file_attached?

      if cover_video.persisted? && cover_video.processing?
        t("cover_videos.show.processing")
      else
        number_to_human_size(cover_video.attachment.byte_size)
      end
    end

    def limits
      t("cover_videos.form.limits",
        formats: CoverVideo.humanized_accepted_content_types.split(", ")
                           .to_sentence(two_words_connector: formats_connector,
                                        last_word_connector: formats_connector),
        size: CoverVideo.max_file_size)
    end

    def formats_connector
      " #{t("custom.user_resources.image_upload.formats_connector")} "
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
      class_name += " -with-still" if still_frame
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
        upload_error: t("cover_videos.form.upload_failed"),
        drop_text: t("custom.user_resources.sheet.drop_here"),
        uploading_text: t("cover_videos.form.uploading", percent: "%{percent}"),
        uploaded_text: t("cover_videos.form.uploaded", name: "%{name}"),
        removed_text: t("cover_videos.form.removed")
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
