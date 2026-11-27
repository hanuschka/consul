require "rails_helper"

describe Mitmachbox::Resources::Windows do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:windows) { described_class.new(client) }

  it "lists the windows of a deployment" do
    answer = { "data" => [] }
    allow(client).to receive(:get).and_return(answer)

    expect(windows.list(7)).to eq(answer)
    expect(client).to have_received(:get).with("/deployments/7/windows")
  end

  it "creates a window" do
    attributes = { kind: "weekly", weekdays: [1, 2], start_minute: 540, end_minute: 720, interval: "normal" }
    allow(client).to receive(:post).and_return({ "id" => 3 })

    expect(windows.create(7, attributes)).to eq({ "id" => 3 })
    expect(client).to have_received(:post).with("/deployments/7/windows", body: attributes)
  end

  it "updates a window" do
    allow(client).to receive(:patch).and_return({ "id" => 3 })

    windows.update(7, 3, { interval: "live" })

    expect(client).to have_received(:patch).with("/deployments/7/windows/3", body: { interval: "live" })
  end

  it "deletes a window" do
    allow(client).to receive(:delete).and_return(nil)

    windows.delete(7, 3)

    expect(client).to have_received(:delete).with("/deployments/7/windows/3")
  end

  it "percent-encodes both ids" do
    allow(client).to receive(:delete).and_return(nil)

    windows.delete("1/../x", "a/b")

    expect(client).to have_received(:delete).with("/deployments/1%2F..%2Fx/windows/a%2Fb")
  end

  it "refuses dot segments before any request" do
    expect { windows.list("..") }.to raise_error(Mitmachbox::NotFoundError)
    expect { windows.update(7, ".", {}) }.to raise_error(Mitmachbox::NotFoundError)
  end
end
