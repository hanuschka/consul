require "rails_helper"

describe CoverVideos::ProcessService do
  let(:proposal) { create(:proposal) }
  let(:dir) { Dir.mktmpdir }

  after { FileUtils.remove_entry(dir) }

  def recording(name, size:, video:, audio: ["-c:a", "aac"])
    path = File.join(dir, name)
    system(
      "ffmpeg", "-nostdin", "-loglevel", "error", "-y",
      "-f", "lavfi", "-i", "testsrc=size=#{size}:rate=10",
      "-f", "lavfi", "-i", "sine=frequency=440",
      "-t", "1", *video, *audio, path,
      exception: true
    )
    path
  end

  def upload(path, content_type)
    CoverVideo.create!(
      cover_videoable: proposal,
      user: proposal.author,
      attachment: Rack::Test::UploadedFile.new(path, content_type, original_filename: File.basename(path))
    ).reload
  end

  def streams_of(cover_video)
    cover_video.attachment.open do |file|
      output, = Open3.capture2("ffprobe", "-v", "error", "-print_format", "json", "-show_streams", file.path)
      JSON.parse(output)["streams"].index_by { |stream| stream["codec_type"] }
    end
  end

  it "converts an HDR HEVC recording from an iPhone to H.264 MP4 of at most 1280 pixels" do
    path = recording(
      "IMG_0001.MOV",
      size: "1920x1080",
      video: ["-c:v", "libx265", "-pix_fmt", "yuv420p10le", "-tag:v", "hvc1", "-x265-params", "log-level=error",
              "-color_primaries", "bt2020", "-color_trc", "arib-std-b67", "-colorspace", "bt2020nc"]
    )

    cover_video = upload(path, "video/quicktime")
    streams = streams_of(cover_video)

    expect(cover_video).to be_ready
    expect(cover_video.attachment.filename.to_s).to eq "IMG_0001.mp4"
    expect(cover_video.attachment.content_type).to eq "video/mp4"
    expect(streams["video"]).to include("codec_name" => "h264", "pix_fmt" => "yuv420p", "width" => 1280, "height" => 720)
    expect(streams["audio"]).to include("codec_name" => "aac")
  end

  it "keeps a small H.264 video at its size without scaling it up" do
    cover_video = upload(file_fixture("cover_video.mp4").to_s, "video/mp4")

    expect(cover_video).to be_ready
    expect(streams_of(cover_video)["video"]).to include("codec_name" => "h264", "width" => 320, "height" => 240)
  end

  it "scales down an H.264 video larger than 1280 pixels" do
    path = recording("large.mp4", size: "1920x1080", video: ["-c:v", "libx264", "-pix_fmt", "yuv420p"])

    cover_video = upload(path, "video/mp4")

    expect(streams_of(cover_video)["video"]).to include("width" => 1280, "height" => 720)
  end

  it "removes the recording location from the video" do
    path = recording(
      "IMG_0002.MOV",
      size: "320x240",
      video: ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-metadata", "location=+52.5200+013.4050/"]
    )

    cover_video = upload(path, "video/quicktime")
    tags = cover_video.attachment.open do |file|
      output, = Open3.capture2("ffprobe", "-v", "error", "-print_format", "json", "-show_format", file.path)
      JSON.parse(output).dig("format", "tags").to_h
    end

    expect(cover_video).to be_ready
    expect(tags.keys.grep(/location/)).to be_empty
  end

  it "marks a broken file as failed and reports it without the file name" do
    path = File.join(dir, "Mein Video.mp4")
    File.binwrite(path, Random.bytes(2048))
    allow(Sentry).to receive(:capture_message)

    cover_video = upload(path, "video/mp4")

    expect(cover_video).to be_failed
    expect(Sentry).to have_received(:capture_message)
      .with("Cover video processing failed", hash_including(level: :warning))
    expect(Sentry).not_to have_received(:capture_message)
      .with(anything, hash_including(extra: hash_including(reason: a_string_including("Mein Video"))))
  end
end
