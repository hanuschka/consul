require "rails_helper"

describe ContentBlocks::ImageCredits do
  let(:image) { create(:admin_image, credits: "©Stadt Jena", width: 1200, height: 800) }
  let(:blob) { image.storage_data.blob }
  let(:blob_key_url) { "/blobs/#{blob.key}/variant?h=1000&w=1200" }
  let(:signed_id_url) { image.custom_thumb_url(width: 925) }

  def apply(html)
    described_class.apply(html) { |credits| "<span class=\"image-credit-label\">#{credits}</span>" }
  end

  def fragment(html)
    Nokogiri::HTML::DocumentFragment.parse(html)
  end

  describe ".apply" do
    it "labels an image addressed by its blob key" do
      result = fragment(apply("<p><img src=\"#{blob_key_url}\"></p>"))
      wrapper = result.at_css("p > span.content-block-image-credit")

      expect(wrapper.at_css("> img")["src"]).to eq blob_key_url
      expect(wrapper.at_css("> .image-credit-label").text).to eq "©Stadt Jena"
    end

    it "labels an image addressed by a signed blob id" do
      expect(signed_id_url).to include("/rails/active_storage/representations/")

      result = fragment(apply("<p><img src=\"#{signed_id_url}\"></p>"))

      expect(result.at_css(".content-block-image-credit .image-credit-label").text).to eq "©Stadt Jena"
    end

    it "labels an image with an absolute address and one known only by its full image address" do
      html = "<img src=\"https://mitmachen.example#{blob_key_url}\">" \
             "<img src=\"/elsewhere.jpg\" data-full-image-url=\"#{image.url_content}\">"

      expect(fragment(apply(html)).css(".image-credit-label").size).to eq 2
    end

    it "returns the body untouched when no image has a credit" do
      image.update!(credits: "")
      html = "<p><img src=\"#{blob_key_url}\"> and <img src=\"/ckeditor_assets/pictures/12/logo.png\"></p>"

      expect(apply(html)).to equal html
    end

    it "shows a changed credit and drops a removed one without touching the body" do
      html = "<p><img src=\"#{blob_key_url}\"></p>"

      image.update!(credits: "©Foto: Muster")
      expect(fragment(apply(html)).at_css(".image-credit-label").text).to eq "©Foto: Muster"

      image.update!(credits: "")
      expect(apply(html)).not_to include("image-credit")
    end

    it "does not trust a signed id it cannot verify" do
      html = "<img src=\"/rails/active_storage/representations/redirect/forged--abc/variant/clippy.jpg\">"

      expect(apply(html)).to eq html
    end

    it "loads the credits of all images of a body with one query" do
      other = create(:admin_image, credits: "©Other", width: 900)
      html = "<img src=\"#{blob_key_url}\"><img src=\"#{signed_id_url}\">" \
             "<img src=\"/blobs/#{other.storage_data.blob.key}\">"
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] if payload[:name] != "SCHEMA" }

      result = ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { apply(html) }

      labels = fragment(result).css(".image-credit-label").map(&:text)

      expect(labels).to eq ["©Stadt Jena", "©Stadt Jena", "©Other"]
      expect(queries.size).to eq 1
    end

    it "runs no query for a body without images" do
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] }

      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { apply("<p>Text</p>") }

      expect(queries).to be_empty
    end

    it "gives logos, pictograms and icons no label" do
      small_original = create(:admin_image, credits: "©Logo", width: 120, height: 120)

      [
        "<img src=\"#{blob_key_url}\" style=\"height:100px !important;width:auto;\">",
        "<img src=\"#{blob_key_url}\" style=\"margin:0;max-width: 140px\">",
        "<img src=\"#{blob_key_url}\" width=\"64\" height=\"64\">",
        "<img src=\"/blobs/#{small_original.storage_data.blob.key}\">"
      ].each do |html|
        expect(apply(html)).not_to include("image-credit")
      end
    end

    it "labels an image whose stated size is large enough" do
      html = "<img src=\"#{blob_key_url}\" style=\"height:300px;width:100%;object-fit:cover\" width=\"600\">"

      expect(apply(html)).to include("image-credit-label")
    end

    it "reads the original width from the file when the image row has none" do
      image.update!(width: nil)
      blob.update!(metadata: blob.metadata.merge("width" => 150, "height" => 100))

      expect(apply("<img src=\"#{blob_key_url}\">")).not_to include("image-credit")
    end

    it "lets the wrapper take over what positioned the image" do
      {
        "<img src=\"#{blob_key_url}\">" => ["content-block-image-credit", nil],
        "<img src=\"#{blob_key_url}\" style=\"display:block;max-width:100%;height:auto;\">" =>
          ["content-block-image-credit -block -fit", nil],
        "<img src=\"#{blob_key_url}\" style=\"display:block;margin:0 auto\">" =>
          ["content-block-image-credit -block -fit -margin", "margin:0 auto"],
        "<img src=\"#{blob_key_url}\" style=\"width:50%;margin-left:auto;margin-right:auto !important;\">" =>
          ["content-block-image-credit -fluid-width -block -margin",
           "width:50%;margin-left:auto;margin-right:auto"],
        "<img src=\"#{blob_key_url}\" style=\"width:50%;height:auto\">" =>
          ["content-block-image-credit -fluid-width -block", "width:50%"],
        "<img src=\"#{blob_key_url}\" style=\"float:right;margin-left:1rem\">" =>
          ["content-block-image-credit -float -margin", "float:right;margin-left:1rem"],
        "<img src=\"#{blob_key_url}\" style=\"margin:0 0 1rem url(x)\">" =>
          ["content-block-image-credit", nil],
        "<figure class=\"image\"><img src=\"#{blob_key_url}\"></figure>" =>
          ["content-block-image-credit -block", nil]
      }.each do |html, (classes, style)|
        wrapper = fragment(apply(html)).at_css("span.content-block-image-credit")

        expect(wrapper["class"]).to eq classes
        expect(wrapper["style"]).to eq style
      end
    end

    it "wraps a picture element as a whole" do
      html = "<picture><source srcset=\"/a.webp\"><img src=\"#{blob_key_url}\"></picture>"

      wrapper = fragment(apply(html)).at_css("span.content-block-image-credit")

      expect(wrapper.at_css("> picture img")).to be_present
      expect(wrapper.at_css("> .image-credit-label")).to be_present
    end

    it "does not label an image twice" do
      once = apply("<p><img src=\"#{blob_key_url}\"></p>")
      twice = apply(once)

      expect(twice).to eq once
      expect(fragment(twice).css(".image-credit-label").size).to eq 1
    end
  end

  describe ".strip" do
    it "takes the label and its wrapper out and keeps the image" do
      labelled = apply("<p>Before <img src=\"#{blob_key_url}\" alt=\"Rathaus\"> after</p>")

      escaped_url = blob_key_url.gsub("&", "&amp;")

      expect(ContentBlocks::ImageCredits.strip(labelled))
        .to eq "<p>Before <img src=\"#{escaped_url}\" alt=\"Rathaus\"> after</p>"
    end

    it "returns a body without labels untouched" do
      html = "<p><img src=\"#{blob_key_url}\"></p>"

      expect(ContentBlocks::ImageCredits.strip(html)).to equal html
    end
  end
end
