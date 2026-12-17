require "rails_helper"

describe Press::Look do
  let(:projekt) { create(:projekt) }

  def look
    described_class.new(projekt.reload).to_h
  end

  def attach_header_image(fixture = "clippy.jpg", content_type = "image/jpeg")
    blob = ActiveStorage::Blob.create_and_upload!(io: file_fixture(fixture).open, filename: fixture,
                                                  content_type: content_type)
    image = Image.new(user: create(:user), imageable: projekt.page, title: "Header")
    image.save!(validate: false)
    ActiveStorage::Attachment.create!(record: image, name: "attachment", blob: blob)
    blob
  end

  def attach_logo
    logo = SiteCustomization::Image.find_or_initialize_by(name: "logo_header")
    logo.image.attach(io: file_fixture("logo_header.png").open, filename: "logo_header.png", content_type: "image/png")
    logo.save!
  end

  describe "the primary colour" do
    it "takes the project's colour first" do
      projekt.update!(color: "#AA0000")
      projekt.page.update!(brand_color: "#00aa00")
      set_setting("brand_color", "#0000aa")

      expect(look["primary"]).to eq "#aa0000"
    end

    it "takes the project page's brand colour when the project has none" do
      projekt.update!(color: "")
      projekt.page.update!(brand_color: "#00aa00")
      set_setting("brand_color", "#0000aa")

      expect(look["primary"]).to eq "#00aa00"
    end

    it "takes the instance's brand colour last" do
      projekt.update!(color: nil)
      projekt.page.update!(brand_color: nil)
      set_setting("brand_color", "#0000aa")

      expect(look["primary"]).to eq "#0000aa"
    end

    it "expands a three-digit hex" do
      projekt.update_column(:color, "#abc")

      expect(look["primary"]).to eq "#aabbcc"
    end

    it "skips a value that is no hex colour" do
      projekt.update_column(:color, "red")
      projekt.page.update!(brand_color: "#12345")
      set_setting("brand_color", "#123456")

      expect(look["primary"]).to eq "#123456"
    end

    it "falls back to a fixed blue without any colour" do
      projekt.update!(color: nil)
      projekt.page.update!(brand_color: nil)
      set_setting("brand_color", "")

      expect(look["primary"]).to eq described_class::FALLBACK_COLOR
    end
  end

  describe "the text colour on the primary colour" do
    it "is dark on yellow" do
      projekt.update!(color: "#ffff00")

      expect(look["on_primary"]).to eq "#1a1a1a"
    end

    it "is white on a dark blue" do
      projekt.update!(color: "#004a83")

      expect(look["on_primary"]).to eq "#ffffff"
    end
  end

  describe "the palette" do
    it "derives a light and a deep shade and readable brand text on white" do
      projekt.update!(color: "#004a83")
      palette = described_class.new(projekt.reload).palette

      expect(palette["light"]).to match(/\A#\h{6}\z/)
      expect(palette["deep"]).to match(/\A#\h{6}\z/)
      expect(palette["brand_text"]).to eq "#004a83"
    end

    it "uses a darker brand text where the primary colour is too light on white" do
      projekt.update!(color: "#ffff00")
      palette = described_class.new(projekt.reload).palette

      expect(described_class.contrast(palette["brand_text"], "#ffffff")).to be >= 3
    end

    it "takes ink, not a muddy darkened primary, for a light primary colour" do
      projekt.update!(color: "#f5c400")
      palette = described_class.new(projekt.reload).palette

      expect(palette["brand_text"]).to eq "#1a1a1a"
      expect(palette["kicker"]).to eq "#1a1a1a"
      expect(described_class.contrast(palette["deep"], "#1a1a1a")).to be < 1.3
      expect(palette["on_deep"]).to eq "#ffffff"
    end

    it "keeps text on the deep wave readable" do
      %w[#004a83 #f5c400 #2e7d32 #e30613 #7fd4ff].each do |color|
        projekt.update!(color: color)
        palette = described_class.new(projekt.reload).palette

        expect(described_class.contrast(palette["on_deep"], palette["deep"])).to be >= 4.5
      end
    end
  end

  describe "images" do
    it "gives nil for a missing header image and logo" do
      expect(look["header_image"]).to be_nil
      expect(look["logo"]).to be_nil
    end

    it "gives the header image and the logo as data URIs" do
      attach_header_image
      attach_logo

      expect(look["header_image"]).to start_with "data:image/jpeg;base64,"
      stored = SiteCustomization::Image.find_by(name: "logo_header").image.download
      expect(look["logo"]).to eq "data:image/png;base64,#{Base64.strict_encode64(stored)}"
    end

    it "flattens a transparent header image onto white" do
      attach_header_image("logo_header.png", "image/png")

      uri = look["header_image"]
      expect(uri).to start_with "data:image/jpeg;base64,"
      jpeg = MiniMagick::Image.read(Base64.strict_decode64(uri.delete_prefix("data:image/jpeg;base64,")))

      expect(jpeg.get_pixels.first.first).to all(be >= 240)
    end

    it "leaves out an image that cannot be shrunk once it is too large to inline" do
      blob = attach_header_image
      blob.update_columns(content_type: "image/svg+xml", byte_size: described_class::INLINE_MAX_BYTES + 1)

      expect(look["header_image"]).to be_nil
    end

    it "gives nil for a logo record without a file" do
      SiteCustomization::Image.find_or_create_by!(name: "logo_header")

      expect(look["logo"]).to be_nil
    end
  end
end
