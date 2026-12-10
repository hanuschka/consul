require "rails_helper"

describe Mitmachbox::Resources::SuspiciousResponses do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:suspicious_responses) { described_class.new(client) }

  it "finds the suspicious responses of a survey" do
    answer = { "online" => [], "device" => [] }
    allow(client).to receive(:get).and_return(answer)

    expect(suspicious_responses.find(7)).to eq(answer)
    expect(client).to have_received(:get).with("/surveys/7/suspicious-responses")
  end

  it "removes them and returns the platform answer" do
    allow(client).to receive(:delete).and_return({ "removed" => 4 })

    expect(suspicious_responses.remove(7)).to eq({ "removed" => 4 })
    expect(client).to have_received(:delete).with("/surveys/7/suspicious-responses")
  end

  it "percent-encodes the survey id" do
    allow(client).to receive(:get).and_return({})

    suspicious_responses.find("1/../x")

    expect(client).to have_received(:get).with("/surveys/1%2F..%2Fx/suspicious-responses")
  end

  it "refuses dot segments before any request" do
    expect { suspicious_responses.remove("..") }.to raise_error(Mitmachbox::NotFoundError)
  end
end
