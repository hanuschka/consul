require "rails_helper"

describe PdfServices::ArchiveImages do
  subject(:images) { described_class.new(base_url: "https://city.example") }

  def upload
    ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new(file_fixture("clippy.jpg").binread), filename: "a.jpg", content_type: "image/jpeg"
    )
  end

  it "reads an uploaded image by its public address, with or without host" do
    key = create(:admin_image).storage_data.blob.key

    expect(images.data_uri("/blobs/#{key}")).to start_with "data:image/jpeg;base64,"
    expect(images.data_uri("https://city.example/blobs/#{key}/variant?w=10")).to start_with "data:image/"
  end

  it "does not read a file that the public address would refuse" do
    expect(images.data_uri("/blobs/#{upload.key}")).to be_nil
  end

  it "does not read a file by a forged signed id" do
    expect(images.data_uri("/rails/active_storage/blobs/redirect/forged--123/a.jpg")).to be_nil
  end

  it "does not load images from other servers" do
    expect(images.data_uri("https://other.example/a.jpg")).to be_nil
    expect(images.data_uri("//other.example/a.jpg")).to be_nil
    expect(images.data_uri("http://169.254.169.254/latest")).to be_nil
  end

  it "reads files in public/ and nothing beside it" do
    expect(images.data_uri("/content_block_samples/playground.jpg")).to start_with "data:image/jpeg;base64,"
    expect(images.data_uri("/../config/database.yml")).to be_nil
    expect(images.data_uri("/%2e%2e/config/database.yml")).to be_nil
    expect(images.data_uri("/robots.txt")).to be_nil
  end
end
