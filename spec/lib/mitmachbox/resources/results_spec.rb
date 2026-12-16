require "rails_helper"

describe Mitmachbox::Resources::Results do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:results) { described_class.new(client) }

  describe "#find" do
    before { allow(client).to receive(:get).and_return({ "summary" => {} }) }

    it "sends no query without filters" do
      expect(results.find(7)).to eq({ "summary" => {} })
      expect(client).to have_received(:get).with("/surveys/7/results", query: {})
    end

    it "sends the given filters and drops nil ones" do
      results.find(7, source: "device", language: "de", basis: "confirmed")

      expect(client).to have_received(:get).with(
        "/surveys/7/results",
        query: { source: "device", language: "de", basis: "confirmed" }
      )
    end

    it "sends an empty location, which means boxes without a place" do
      results.find(7, source: "device", location: "")

      expect(client).to have_received(:get).with(
        "/surveys/7/results",
        query: { source: "device", location: "" }
      )
    end

    it "percent-encodes the survey id" do
      results.find("1/../x")

      expect(client).to have_received(:get).with("/surveys/1%2F..%2Fx/results", query: {})
    end
  end

  describe "#export_csv" do
    it "downloads the CSV with the download timeout" do
      allow(client).to receive(:get_raw).and_return("a,b")

      expect(results.export_csv(7)).to eq("a,b")
      expect(client).to have_received(:get_raw).with(
        "/surveys/7/results/export",
        read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT
      )
    end
  end
end
