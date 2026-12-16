# The pixel size of a raster picture (PNG, JPEG) as [width, height], measured
# with MiniMagick (ImageMagick's identify), or [nil, nil] when it cannot be
# read. The platform takes the size with an asset upload to warn about a
# picture too small to print; it does not measure the file itself.
module Mitmachbox::ImageSize
  NONE = [nil, nil].freeze

  def self.of_path(path)
    MiniMagick::Image.new(path.to_s).dimensions
  rescue MiniMagick::Error, MiniMagick::Invalid, Errno::ENOENT
    NONE
  end

  def self.of_data(data)
    MiniMagick::Image.read(data).dimensions
  rescue MiniMagick::Error, MiniMagick::Invalid
    NONE
  end
end
