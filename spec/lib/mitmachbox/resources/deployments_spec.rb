require "rails_helper"

describe Mitmachbox::Resources::Deployments do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:deployments) { described_class.new(client) }

  before { allow(client).to receive(:post).and_return({ "id" => 1 }) }

  it "sends the same body as before when only the old arguments are given" do
    deployments.create(assignment_id: 4, survey_id: 5)

    expect(client).to have_received(:post).with("/deployments", body: { assignment_id: 4, survey_id: 5, location: nil })
  end

  it "sends no windows and no replace_schedule key without them" do
    deployments.create(assignment_id: 4, survey_id: 5, location: "Foyer")

    expect(client).to have_received(:post) do |_path, body:|
      expect(body).to eq({ assignment_id: 4, survey_id: 5, location: "Foyer" })
      expect(body).not_to have_key(:windows)
      expect(body).not_to have_key(:replace_schedule)
    end
  end

  it "sends windows and replace_schedule when given" do
    window = { kind: "weekly", weekdays: [1], start_minute: 540, end_minute: 720, interval: "normal" }

    deployments.create(assignment_id: 4, survey_id: 5, windows: [window], replace_schedule: true)

    expect(client).to have_received(:post).with(
      "/deployments",
      body: { assignment_id: 4, survey_id: 5, location: nil, windows: [window], replace_schedule: true }
    )
  end

  it "sends replace_schedule false" do
    deployments.create(assignment_id: 4, survey_id: 5, replace_schedule: false)

    expect(client).to have_received(:post).with(
      "/deployments",
      body: { assignment_id: 4, survey_id: 5, location: nil, replace_schedule: false }
    )
  end
end
