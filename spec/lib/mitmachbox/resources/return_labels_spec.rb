require "rails_helper"

describe Mitmachbox::Resources::ReturnLabels do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:return_labels) { described_class.new(client) }

  def not_found(code)
    Mitmachbox::NotFoundError.new(http_status: 404, api_code: code, api_message: "none")
  end

  describe "#find" do
    it "gets the return label of the assignment" do
      allow(client).to receive(:get).and_return({ "ret_number" => "R1" })

      expect(return_labels.find(5)).to eq({ "ret_number" => "R1" })
      expect(client).to have_received(:get).with("/assignments/5/return-label")
    end

    it "answers nil for no_return_label" do
      allow(client).to receive(:get).and_raise(not_found("no_return_label"))

      expect(return_labels.find(5)).to be_nil
    end

    it "raises other not-found errors" do
      allow(client).to receive(:get).and_raise(not_found("assignment_not_found"))

      expect { return_labels.find(5) }.to raise_error(Mitmachbox::NotFoundError)
    end

    it "raises other errors" do
      allow(client).to receive(:get).and_raise(Mitmachbox::ConnectionError)

      expect { return_labels.find(5) }.to raise_error(Mitmachbox::ConnectionError)
    end

    it "percent-encodes the id" do
      allow(client).to receive(:get).and_return({})

      return_labels.find("a/b")

      expect(client).to have_received(:get).with("/assignments/a%2Fb/return-label")
    end
  end

  it "creates the label with the shipper" do
    shipper = { name: "Stadt X", street: "Weg 1" }
    allow(client).to receive(:post).and_return({ "ret_number" => "R1" })

    expect(return_labels.create(5, shipper: shipper)).to eq({ "ret_number" => "R1" })
    expect(client).to have_received(:post)
      .with("/assignments/5/return-label", body: { shipper: shipper }, read_timeout: 120)
  end

  it "waits longer than the DHL calls of the platform before it answers" do
    expect(described_class::CREATE_READ_TIMEOUT).to eq(120)
  end

  it "downloads the label pdf and the qr png with the download timeout" do
    allow(client).to receive(:get_raw).and_return("BYTES")

    expect(return_labels.label_pdf(5)).to eq("BYTES")
    expect(return_labels.qr_png(5)).to eq("BYTES")
    expect(client).to have_received(:get_raw)
      .with("/assignments/5/return-label/label.pdf", read_timeout: 90)
    expect(client).to have_received(:get_raw)
      .with("/assignments/5/return-label/qr.png", read_timeout: 90)
  end

  it "percent-encodes the id of a download" do
    allow(client).to receive(:get_raw).and_return("")

    return_labels.label_pdf("a/b")

    expect(client).to have_received(:get_raw)
      .with("/assignments/a%2Fb/return-label/label.pdf", read_timeout: 90)
  end
end
