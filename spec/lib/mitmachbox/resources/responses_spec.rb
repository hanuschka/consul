require "rails_helper"

describe Mitmachbox::Resources::Responses do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:responses) { described_class.new(client) }
  let(:base_args) { { participant_key: "k", survey_version_id: 5, answers: [] } }

  before { allow(client).to receive(:post).and_return({}) }

  it "sends the language when given" do
    responses.create(3, **base_args, language: "tr")

    expect(client).to have_received(:post).with(
      "/surveys/3/responses",
      body: { participant_key: "k", survey_version_id: 5, answers: [], language: "tr" }
    )
  end

  it "sends the client digest when given" do
    responses.create(3, **base_args, client_digest: "d" * 32)

    expect(client).to have_received(:post).with(
      "/surveys/3/responses",
      body: { participant_key: "k", survey_version_id: 5, answers: [], client_digest: "d" * 32 }
    )
  end

  it "leaves the language out when not given" do
    responses.create(3, **base_args)

    expect(client).to have_received(:post).with(
      "/surveys/3/responses",
      body: { participant_key: "k", survey_version_id: 5, answers: [] }
    )
  end
end
