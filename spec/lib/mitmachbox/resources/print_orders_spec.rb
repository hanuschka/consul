require "rails_helper"

describe Mitmachbox::Resources::PrintOrders do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:print_orders) { described_class.new(client) }

  it "lists the orders with the options" do
    answer = { "data" => [], "options" => { "kinds" => [] } }
    allow(client).to receive(:get).and_return(answer)

    expect(print_orders.list(7)).to eq(answer)
    expect(client).to have_received(:get).with("/projects/7/print-orders")
  end

  it "lists the orders of the whole organisation page by page" do
    answer = { "data" => [], "meta" => { "total_pages" => 1 } }
    allow(client).to receive(:get).and_return(answer)

    expect(print_orders.list_all).to eq(answer)
    expect(client).to have_received(:get).with("/print-orders", query: { page: 1, per_page: 25 })

    print_orders.list_all(page: 3)

    expect(client).to have_received(:get).with("/print-orders", query: { page: 3, per_page: 25 })
  end

  it "narrows the organisation's orders to a status" do
    allow(client).to receive(:get).and_return({})

    print_orders.list_all(page: 2, status: "bestellt")

    expect(client).to have_received(:get).with("/print-orders", query: { page: 2, per_page: 25, status: "bestellt" })
  end

  it "creates an order" do
    attributes = { kind: "tafel", quantity: 2, delivery_address: "Weg 1", contact_name: "Ina" }
    allow(client).to receive(:post).and_return({ "id" => 9 })

    expect(print_orders.create(7, attributes)).to eq({ "id" => 9 })
    expect(client).to have_received(:post).with("/projects/7/print-orders", body: attributes, read_timeout: 150)
  end

  it "waits for the platform to render the print file before it answers" do
    expect(described_class::CREATE_READ_TIMEOUT).to eq(150)
  end

  it "percent-encodes the project id" do
    allow(client).to receive(:get).and_return({})

    print_orders.list("a/b")

    expect(client).to have_received(:get).with("/projects/a%2Fb/print-orders")
  end
end
