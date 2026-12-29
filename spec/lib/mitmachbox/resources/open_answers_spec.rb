require "rails_helper"

describe Mitmachbox::Resources::OpenAnswers do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:open_answers) { described_class.new(client) }

  describe "#list" do
    before { allow(client).to receive(:get).and_return({ "data" => [] }) }

    it "sends no query without filters" do
      expect(open_answers.list(7)).to eq({ "data" => [] })
      expect(client).to have_received(:get).with("/surveys/7/open-answers", query: {})
    end

    it "sends the given filters and drops nil ones" do
      open_answers.list(7, question_id: 4, page: 2, source: "device", location: "", language: "de", include_hidden: true)

      expect(client).to have_received(:get).with(
        "/surveys/7/open-answers",
        query: { question_id: 4, page: 2, source: "device", location: "", language: "de", include_hidden: true }
      )
    end

    it "sends include_hidden: false" do
      open_answers.list(7, include_hidden: false)

      expect(client).to have_received(:get).with("/surveys/7/open-answers", query: { include_hidden: false })
    end
  end

  describe "#update" do
    it "patches hidden and returns the item" do
      allow(client).to receive(:patch).and_return({ "id" => 3, "hidden" => true })

      expect(open_answers.update(7, 3, hidden: true)).to eq({ "id" => 3, "hidden" => true })
      expect(client).to have_received(:patch).with("/surveys/7/open-answers/3", body: { hidden: true })
    end

    it "sends hidden: false" do
      allow(client).to receive(:patch).and_return({})

      open_answers.update(7, 3, hidden: false)

      expect(client).to have_received(:patch).with("/surveys/7/open-answers/3", body: { hidden: false })
    end
  end

  describe "#delete" do
    it "deletes the answer" do
      allow(client).to receive(:delete).and_return(nil)

      open_answers.delete(7, 3)

      expect(client).to have_received(:delete).with("/surveys/7/open-answers/3")
    end
  end

  describe "#export_csv" do
    before { allow(client).to receive(:get_raw).and_return("a,b") }

    it "downloads the CSV with the download timeout" do
      expect(open_answers.export_csv(7)).to eq("a,b")
      expect(client).to have_received(:get_raw).with(
        "/surveys/7/open-answers/export",
        query: {},
        read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT
      )
    end

    it "sends include_hidden" do
      open_answers.export_csv(7, include_hidden: true)

      expect(client).to have_received(:get_raw).with(
        "/surveys/7/open-answers/export",
        query: { include_hidden: true },
        read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT
      )
    end
  end

  it "percent-encodes both ids" do
    allow(client).to receive(:delete).and_return(nil)

    open_answers.delete("1/../x", "a/b")

    expect(client).to have_received(:delete).with("/surveys/1%2F..%2Fx/open-answers/a%2Fb")
  end

  it "refuses dot segments before any request" do
    expect { open_answers.list("..") }.to raise_error(Mitmachbox::NotFoundError)
    expect { open_answers.update(7, ".", hidden: true) }.to raise_error(Mitmachbox::NotFoundError)
  end
end
