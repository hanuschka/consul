# Shrinks an uploaded image before it is stored. Opaque images become a
# progressive JPEG. Images with transparent pixels keep their own format,
# because JPEG has no alpha channel and would turn the transparency black.
module ImageUploadCompressor
  ALPHA_FORMATS = {
    "image/png" => "png",
    "image/webp" => "webp",
    "image/avif" => "avif"
  }.freeze

  QUALITY = 87

  def self.call(path, content_type:, max_width:, max_height:)
    if transparent?(path, content_type)
      return resize_in_own_format(path, ALPHA_FORMATS[content_type], max_width, max_height)
    end

    compress_to_jpeg(path, max_width, max_height)
  end

  # An unreadable image counts as opaque, which keeps the JPEG path it took
  # before transparency was considered.
  def self.transparent?(path, content_type)
    ALPHA_FORMATS.key?(content_type) && ImageMagickCommand.opaque?(path) == false
  end

  # The format is set explicitly: left to itself, image_processing derives it
  # from the file extension and falls back to JPEG when there is none.
  def self.resize_in_own_format(path, format, max_width, max_height)
    pipeline =
      ImageProcessing::MiniMagick
        .source(path)
        .convert(format)
        .resize_to_limit(max_width, max_height)

    if format != "png"
      pipeline = pipeline.saver(quality: QUALITY)
    end

    pipeline.call
  end

  def self.compress_to_jpeg(path, max_width, max_height)
    ImageProcessing::MiniMagick
      .source(path)
      .convert("jpg")
      .resize_to_limit(max_width, max_height)
      .saver(quality: QUALITY, interlace: "Line")
      .call
  end

  private_class_method :transparent?, :resize_in_own_format, :compress_to_jpeg
end
