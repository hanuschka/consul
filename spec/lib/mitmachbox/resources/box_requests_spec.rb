require "rails_helper"

describe Mitmachbox::Resources::BoxRequests do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:box_requests) { described_class.new(client) }

  it "lists the requests of a page" do
    answer = { "data" => [], "meta" => {} }
    allow(client).to receive(:get).and_return(answer)

    expect(box_requests.list).to eq(answer)
    expect(client).to have_received(:get).with("/box-requests", query: { page: 1 })

    box_requests.list(page: 2)

    expect(client).to have_received(:get).with("/box-requests", query: { page: 2 })

    box_requests.list(page: 3, per_page: 200)

    expect(client).to have_received(:get).with("/box-requests", query: { page: 3, per_page: 200 })
  end

  it "creates a request" do
    attributes = { kind: "order", quantity: 2, package: "standard", message: "Bitte" }
    allow(client).to receive(:post).and_return({ "id" => 4 })

    expect(box_requests.create(attributes)).to eq({ "id" => 4 })
    expect(client).to have_received(:post).with("/box-requests", body: attributes)
  end
end
