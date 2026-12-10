require "rails_helper"

describe Mitmachbox::Resources::Dauertafel do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:dauertafel) { described_class.new(client) }

  describe "#find" do
    it "gets the Dauertafel" do
      allow(client).to receive(:get).and_return({ "id" => 1, "source" => "design" })

      expect(dauertafel.find).to eq({ "id" => 1, "source" => "design" })
      expect(client).to have_received(:get).with("/dauertafel")
    end

    it "answers nil on 404" do
      allow(client).to receive(:get).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

      expect(dauertafel.find).to be_nil
    end

    it "answers nil on a null or empty body" do
      [nil, "", {}].each do |body|
        allow(client).to receive(:get).and_return(body)

        expect(dauertafel.find).to be_nil
      end
    end

    it "raises other errors" do
      allow(client).to receive(:get).and_raise(Mitmachbox::ApiError.new(http_status: 503))

      expect { dauertafel.find }.to raise_error(Mitmachbox::ApiError)
    end
  end

  it "gets the options" do
    allow(client).to receive(:get).and_return({ "templates" => [] })

    expect(dauertafel.options).to eq({ "templates" => [] })
    expect(client).to have_received(:get).with("/dauertafel/options")
  end

  it "puts the attributes" do
    attributes = { design: { template: "klar" }, content: { kopfzeile: "Stadt" } }
    allow(client).to receive(:put).and_return({ "id" => 1 })

    expect(dauertafel.update(attributes)).to eq({ "id" => 1 })
    expect(client).to have_received(:put).with("/dauertafel", body: attributes)
  end

  describe "downloads" do
    before { allow(client).to receive(:get_raw).and_return("BYTES") }

    it "reads the plate pdf, the template pdf and the preview png with the download timeout" do
      expect(dauertafel.plate_pdf).to eq("BYTES")
      expect(dauertafel.template_pdf).to eq("BYTES")
      expect(dauertafel.plate_png).to eq("BYTES")

      expect(client).to have_received(:get_raw).with("/dauertafel/platte.pdf", read_timeout: 90)
      expect(client).to have_received(:get_raw).with("/dauertafel/vorlage.pdf", read_timeout: 90)
      expect(client).to have_received(:get_raw).with("/dauertafel/platte.png", read_timeout: 90)
    end

    it "reads a style card by its escaped style key" do
      expect(dauertafel.style_png("klar")).to eq("BYTES")
      dauertafel.style_png("a b")

      expect(client).to have_received(:get_raw).with("/dauertafel/style-previews/klar", read_timeout: 90)
      expect(client).to have_received(:get_raw).with("/dauertafel/style-previews/a%20b", read_timeout: 90)
    end
  end

  describe "uploads" do
    let(:io) { StringIO.new("PDF") }

    before { allow(client).to receive(:post_multipart).and_return({ "id" => 1 }) }

    it "uploads the finished plate as a pdf" do
      expect(dauertafel.upload_plate(file: io, filename: "platte.pdf")).to eq({ "id" => 1 })

      expect(client).to have_received(:post_multipart).with(
        "/dauertafel/plate-upload",
        file: io, filename: "platte.pdf", content_type: "application/pdf"
      )
    end

    it "uploads an asset with its role" do
      dauertafel.upload_asset(file: io, filename: "logo.png", role: "logo")

      expect(client).to have_received(:post_multipart).with(
        "/dauertafel/assets",
        file: io, filename: "logo.png", content_type: "image/png", fields: { role: "logo" }
      )
    end

    it "sends the picture size when both sides are known" do
      dauertafel.upload_asset(file: io, filename: "bild.jpg", role: "image", width: 3000, height: 2000)

      expect(client).to have_received(:post_multipart).with(
        "/dauertafel/assets",
        file: io, filename: "bild.jpg", content_type: "image/jpeg",
        fields: { role: "image", width: "3000", height: "2000" }
      )
    end

    it "leaves the size out when one side is missing" do
      dauertafel.upload_asset(file: io, filename: "logo.svg", role: "strip_logo", width: nil, height: 40)

      expect(client).to have_received(:post_multipart).with(
        "/dauertafel/assets",
        file: io, filename: "logo.svg", content_type: "image/svg+xml", fields: { role: "strip_logo" }
      )
    end
  end

  describe "deletes" do
    before { allow(client).to receive(:delete).and_return(nil) }

    it "removes the plate upload" do
      dauertafel.delete_plate_upload

      expect(client).to have_received(:delete).with("/dauertafel/plate-upload")
    end

    it "removes an asset and percent-encodes its id" do
      dauertafel.delete_asset("a/b")

      expect(client).to have_received(:delete).with("/dauertafel/assets/a%2Fb")
    end
  end
end
