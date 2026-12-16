require "rails_helper"

describe AdminImage do
  let(:one_pixel_gif) do
    "GIF89a\x01\x00\x01\x00\x80\x00\x00\xFF\xFF\xFF\x00\x00\x00!\xF9\x04\x01\x00\x00\x00\x00" \
      ",\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02D\x01\x00;".b
  end
  let(:xml_error_body) { "<?xml version=\"1.0\"?><Error><Code>AuthenticationFailed</Code></Error>" }

  def attached_image(io:, filename:, content_type:)
    AdminImage.new(title: filename, data_file_name: filename, data_content_type: content_type).tap do |image|
      image.storage_data.attach(io: io, filename: filename, content_type: content_type)
      image.save!(validate: false)
    end
  end

  describe "thumbnail and content urls" do
    it "resizes a JPEG through variants" do
      image = create(:admin_image)

      expect(image).to be_previewable
      expect(image.custom_thumb_url(width: 600, height: 600)).to include("/rails/active_storage/representations/")
      expect(image.url_content).to start_with("/blobs/#{image.storage_data.blob.key}/variant")
    end

    it "serves a GIF and an SVG as the original file" do
      gif = attached_image(io: StringIO.new(one_pixel_gif), filename: "loader.gif", content_type: "image/gif")
      svg = attached_image(
        io: file_fixture("poi_category_icon.svg").open,
        filename: "icon.svg",
        content_type: "image/svg+xml"
      )

      [gif, svg].each do |image|
        original_path = "/blobs/#{image.storage_data.blob.key}"

        expect(image).to be_previewable
        expect(image.custom_thumb_url(width: 600, height: 600)).to eq(original_path)
        expect(image.gallery_thumb_url).to eq(original_path)
        expect(image.url_content).to eq(original_path)
        expect(image.content_block_thumb_url).to eq(original_path)
      end
    end

    it "has no thumbnail for a file that is not an image despite its PNG name" do
      image = attached_image(io: StringIO.new(xml_error_body), filename: "photo.png", content_type: "image/png")

      expect(image.storage_data.blob.content_type).to eq("application/xml")
      expect(image).not_to be_previewable
      expect(image.custom_thumb_url(width: 600, height: 600)).to be_nil
      expect(image.gallery_thumb_url).to be_nil
      expect(image.url_thumb).to be_nil
      expect(image.url_content).to eq("/blobs/#{image.storage_data.blob.key}")
    end
  end

  describe "credits" do
    it "is empty for a stored image and is saved without surrounding spaces" do
      image = create(:admin_image)

      expect(image.credits).to eq ""

      image.update!(credits: "  ©Stadt Jena ")

      expect(image.reload.credits).to eq "©Stadt Jena"
    end

    it "is limited to 255 characters" do
      image = build(:admin_image, credits: "a" * 256)

      expect(image).not_to be_valid
      expect(image.errors[:credits]).to be_present
    end
  end

  it "rejects an upload whose content is not an allowed image type" do
    image = AdminImage.new(title: "photo.png")
    image.storage_data.attach(io: StringIO.new(xml_error_body), filename: "photo.png", content_type: "image/png")

    expect(image).not_to be_valid
    expect(image.errors[:storage_data]).to be_present
  end
end
