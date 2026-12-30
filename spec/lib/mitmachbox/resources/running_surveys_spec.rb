require "rails_helper"

describe Mitmachbox::Resources::RunningSurveys do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:running_surveys) { described_class.new(client) }

  it "gets the running surveys of the organisation" do
    answer = { "surveys" => [{ "survey_id" => 3 }] }
    allow(client).to receive(:get).and_return(answer)

    expect(running_surveys.find).to eq(answer)
    expect(client).to have_received(:get).with("/running-surveys")
  end
end
