require "rails_helper"

describe Mitmachbox::Resources::Alerts do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:alerts) { described_class.new(client) }

  it "lists the first page of 50 by default" do
    answer = { "data" => [], "meta" => { "total_count" => 0 } }
    allow(client).to receive(:get).and_return(answer)

    expect(alerts.list).to eq(answer)
    expect(client).to have_received(:get).with("/alerts", query: { page: 1, per_page: 50 })
  end

  it "passes page and page size" do
    allow(client).to receive(:get).and_return({})

    alerts.list(page: 3, per_page: 20)

    expect(client).to have_received(:get).with("/alerts", query: { page: 3, per_page: 20 })
  end
end
