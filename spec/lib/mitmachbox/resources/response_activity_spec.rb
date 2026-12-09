require "rails_helper"

describe Mitmachbox::Resources::ResponseActivity do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:response_activity) { described_class.new(client) }

  it "gets the activity of the last 14 days by default" do
    answer = { "surveys" => [], "devices" => [] }
    allow(client).to receive(:get).and_return(answer)

    expect(response_activity.find).to eq(answer)
    expect(client).to have_received(:get).with("/response-activity", query: { days: 14 })
  end

  it "passes the number of days" do
    allow(client).to receive(:get).and_return({})

    response_activity.find(days: 30)

    expect(client).to have_received(:get).with("/response-activity", query: { days: 30 })
  end
end
