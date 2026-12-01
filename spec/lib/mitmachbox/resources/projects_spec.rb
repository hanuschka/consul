require "rails_helper"

describe Mitmachbox::Resources::Projects do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:projects) { described_class.new(client) }

  describe "#find" do
    it "gets the project" do
      allow(client).to receive(:get).and_return({ "id" => 7 })

      expect(projects.find(7)).to eq({ "id" => 7 })
      expect(client).to have_received(:get).with("/projects/7")
    end

    it "percent-encodes the id" do
      allow(client).to receive(:get).and_return({})

      projects.find("a/b")

      expect(client).to have_received(:get).with("/projects/a%2Fb")
    end

    it "refuses a dot segment" do
      allow(client).to receive(:get)

      expect { projects.find("..") }.to raise_error(Mitmachbox::NotFoundError)
      expect(client).not_to have_received(:get)
    end
  end

  describe "#update" do
    before { allow(client).to receive(:put).and_return({ "id" => 7 }) }

    it "puts the allowed attributes" do
      attributes = {
        content: { headline: "Hallo" },
        design: "elegant",
        brand_colors: { primary: "#112233" },
        style_direction: "amtlich",
        tafel_source: "design",
        foil_source: "generated"
      }

      expect(projects.update(7, attributes)).to eq({ "id" => 7 })
      expect(client).to have_received(:put).with("/projects/7", body: attributes)
    end

    it "accepts string keys" do
      projects.update(7, "content" => { "headline" => "Hallo" })

      expect(client).to have_received(:put).with("/projects/7", body: { "content" => { "headline" => "Hallo" } })
    end

    it "refuses any other key locally" do
      expect { projects.update(7, content: {}, name: "x") }.to raise_error(ArgumentError, /name/)
      expect(client).not_to have_received(:put)
    end
  end

  describe "downloads" do
    before { allow(client).to receive(:get_raw).and_return("BYTES") }

    {
      tafel_pdf: "tafel.pdf",
      foil_pdf: "folie.pdf",
      tafel_template_pdf: "tafel-template.pdf",
      foil_template_pdf: "folien-vorlage.pdf",
      tafel_png: "tafel.png",
      foil_png: "folie.png"
    }.each do |method_name, file|
      it "#{method_name} returns the raw bytes of #{file}, waiting up to 90 seconds" do
        expect(projects.public_send(method_name, 7)).to eq("BYTES")
        expect(client).to have_received(:get_raw).with("/projects/7/#{file}", read_timeout: 90)
      end
    end
  end

  describe "style cards" do
    it "style_png returns the raw bytes of the style card, waiting up to 90 seconds" do
      allow(client).to receive(:get_raw).and_return("BYTES")

      expect(projects.style_png(7, "klar")).to eq("BYTES")
      expect(client).to have_received(:get_raw).with("/projects/7/style-previews/klar", read_timeout: 90)
    end
  end

  describe "assets" do
    let(:io) { StringIO.new("img") }

    before do
      allow(client).to receive(:post_multipart).and_return({ "id" => 3 })
      allow(client).to receive(:delete).and_return({ "ok" => true })
    end

    it "uploads an asset with role asset" do
      result = projects.upload_asset(7, io: io, filename: "logo.png", content_type: "image/png")

      expect(result).to eq({ "id" => 3 })
      expect(client).to have_received(:post_multipart).with(
        "/projects/7/files",
        file: io, filename: "logo.png", content_type: "image/png", fields: { role: "asset" }
      )
    end

    it "sends the pixel size of the asset when it is known" do
      projects.upload_asset(7, io: io, filename: "logo.png", content_type: "image/png", width: 3000, height: 2000)

      expect(client).to have_received(:post_multipart).with(
        "/projects/7/files",
        file: io, filename: "logo.png", content_type: "image/png",
        fields: { role: "asset", width: "3000", height: "2000" }
      )
    end

    it "leaves out a size that is not known" do
      projects.upload_asset(7, io: io, filename: "logo.svg", content_type: "image/svg+xml", width: nil, height: 40)

      expect(client).to have_received(:post_multipart).with(
        "/projects/7/files",
        file: io, filename: "logo.svg", content_type: "image/svg+xml", fields: { role: "asset" }
      )
    end

    it "deletes an asset" do
      projects.delete_asset(7, 3)

      expect(client).to have_received(:delete).with("/projects/7/files/3")
    end

    it "encodes the asset id" do
      projects.delete_asset(7, "x/y")

      expect(client).to have_received(:delete).with("/projects/7/files/x%2Fy")
    end
  end

  describe "board and foil uploads" do
    let(:io) { StringIO.new("%PDF") }

    before do
      allow(client).to receive(:post_multipart).and_return({ "ok" => true })
      allow(client).to receive(:delete).and_return({ "ok" => true })
    end

    it "uploads a board pdf" do
      projects.upload_tafel(7, io: io, filename: "tafel.pdf")

      expect(client).to have_received(:post_multipart).with(
        "/projects/7/tafel-upload",
        file: io, filename: "tafel.pdf", content_type: "application/pdf"
      )
    end

    it "uploads a foil pdf" do
      projects.upload_foil(7, io: io, filename: "folie.pdf")

      expect(client).to have_received(:post_multipart).with(
        "/projects/7/foil-upload",
        file: io, filename: "folie.pdf", content_type: "application/pdf"
      )
    end

    it "deletes the board upload" do
      expect(projects.delete_tafel_upload(7)).to eq({ "ok" => true })
      expect(client).to have_received(:delete).with("/projects/7/tafel-upload")
    end

    it "deletes the foil upload" do
      projects.delete_foil_upload(7)

      expect(client).to have_received(:delete).with("/projects/7/foil-upload")
    end
  end
end
