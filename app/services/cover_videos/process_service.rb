class CoverVideos::ProcessService < ApplicationService
  class ProcessingError < StandardError; end

  MAX_DIMENSION = 1280
  PROBE_TIMEOUT = 30.seconds
  CONVERT_TIMEOUT = 15.minutes
  MEMORY_LIMIT = 4.gigabytes
  HDR_TRANSFERS = %w[arib-std-b67 smpte2084].freeze

  def initialize(cover_video)
    @cover_video = cover_video
  end

  def call
    return unless @cover_video.processing? && @cover_video.attachment.attached?

    Dir.mktmpdir("cover_video") do |dir|
      output_path = File.join(dir, "video.mp4")

      @cover_video.attachment.open do |file|
        streams = probe(file.path)
        convert(file.path, output_path, ffmpeg_arguments(streams))
      end

      @cover_video.attachment = {
        io: File.open(output_path),
        filename: "#{@cover_video.attachment.filename.base}.mp4",
        content_type: "video/mp4"
      }
      @cover_video.status = :ready
      @cover_video.save!
    end
  rescue StandardError => e
    fail_with("#{e.class}: #{e.message}")
  end

  private

    def probe(path)
      result = GuardedCommand.run(
        "ffprobe", "-v", "error", "-print_format", "json", "-show_streams", path,
        timeout: PROBE_TIMEOUT
      )
      raise ProcessingError, "ffprobe #{result.failure_reason}" unless result.success?

      streams = JSON.parse(result.stdout).fetch("streams", [])
      raise ProcessingError, "no video stream" if streams.none? { |stream| stream["codec_type"] == "video" }

      streams
    rescue JSON::ParserError
      raise ProcessingError, "ffprobe returned no JSON"
    end

    def convert(input_path, output_path, arguments)
      result = GuardedCommand.run(
        "ffmpeg", "-nostdin", "-v", "error", "-y", "-i", input_path,
        "-map", "0:v:0", "-map", "0:a:0?", "-map_metadata", "-1", "-map_chapters", "-1", *arguments,
        "-movflags", "+faststart", output_path,
        timeout: CONVERT_TIMEOUT, memory_limit: MEMORY_LIMIT
      )
      raise ProcessingError, "ffmpeg #{result.failure_reason}: #{result.stderr.strip.truncate(300)}" unless result.success?
    end

    def ffmpeg_arguments(streams)
      video = streams.find { |stream| stream["codec_type"] == "video" }
      audio = streams.find { |stream| stream["codec_type"] == "audio" }

      if web_ready?(video, audio)
        ["-c", "copy"]
      else
        [
          "-vf", video_filter(video),
          "-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p", "-threads", "2",
          "-c:a", "aac", "-b:a", "128k"
        ]
      end
    end

    def web_ready?(video, audio)
      video["codec_name"] == "h264" &&
        video["pix_fmt"] == "yuv420p" &&
        [video["width"], video["height"]].compact.max.to_i <= MAX_DIMENSION &&
        (audio.nil? || audio["codec_name"] == "aac")
    end

    def video_filter(video)
      scale = "scale=w='min(#{MAX_DIMENSION},iw)':h='min(#{MAX_DIMENSION},ih)':" \
              "force_original_aspect_ratio=decrease:force_divisible_by=2"

      if HDR_TRANSFERS.include?(video["color_transfer"])
        "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=hable:desat=0," \
          "zscale=t=bt709:m=bt709:r=tv,format=yuv420p,#{scale}"
      else
        "#{scale},format=yuv420p"
      end
    end

    def fail_with(reason)
      @cover_video.reload.update_columns(status: "failed", updated_at: Time.current)

      Sentry.capture_message(
        "Cover video processing failed",
        level: :warning,
        extra: {
          cover_video_id: @cover_video.id,
          cover_videoable: "#{@cover_video.cover_videoable_type} #{@cover_video.cover_videoable_id}",
          reason: reason
        }
      )
    end
end
