require "rails_helper"

describe Mitmachbox::Resources::WifiNetworks do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:wifi_networks) { described_class.new(client) }

  it "lists the networks of an assignment" do
    answer = { "data" => [] }
    allow(client).to receive(:get).and_return(answer)

    expect(wifi_networks.list(4)).to eq(answer)
    expect(client).to have_received(:get).with("/assignments/4/wifi-networks")
  end

  it "creates a network" do
    allow(client).to receive(:post).and_return({ "id" => 9 })

    wifi_networks.create(4, ssid: "Rathaus", password: "geheim1234")

    expect(client).to have_received(:post)
      .with("/assignments/4/wifi-networks", body: { ssid: "Rathaus", password: "geheim1234" })
  end

  it "sends a missing password as JSON null for an open network" do
    allow(client).to receive(:post).and_return({ "id" => 9 })

    wifi_networks.create(4, ssid: "Offen", password: nil)

    expect(client).to have_received(:post)
      .with("/assignments/4/wifi-networks", body: { ssid: "Offen", password: nil })
  end

  it "updates the password" do
    allow(client).to receive(:patch).and_return({ "id" => 9 })

    wifi_networks.update(4, 9, password: "neu-passwort")

    expect(client).to have_received(:patch)
      .with("/assignments/4/wifi-networks/9", body: { password: "neu-passwort" })
  end

  it "deletes a network" do
    allow(client).to receive(:delete).and_return(nil)

    wifi_networks.delete(4, 9)

    expect(client).to have_received(:delete).with("/assignments/4/wifi-networks/9")
  end

  it "reorders the networks" do
    allow(client).to receive(:put).and_return({ "data" => [] })

    wifi_networks.reorder(4, [3, 1, 2])

    expect(client).to have_received(:put).with("/assignments/4/wifi-networks/order", body: { ids: [3, 1, 2] })
  end

  it "percent-encodes both ids" do
    allow(client).to receive(:delete).and_return(nil)

    wifi_networks.delete("1/../x", "a/b")

    expect(client).to have_received(:delete).with("/assignments/1%2F..%2Fx/wifi-networks/a%2Fb")
  end

  describe "over the wire" do
    let(:user) { instance_double(User, id: 1, name: "Ina", email: "ina@example.org") }
    let(:real_client) { Mitmachbox::Client.new(acting_user: user) }
    let(:ok_response) do
      instance_double(HTTParty::Response, code: 200, success?: true, parsed_response: {}, body: "{}")
    end

    before do
      allow(Mitmachbox).to receive_messages(base_url: "https://box.test", org_id: 1)
      allow(Mitmachbox::TokenProvider).to receive(:access_token).and_return("t")
      allow(Mitmachbox::Client).to receive(:patch).and_return(ok_response)
    end

    it "sends password null as JSON null for update with nil" do
      real_client.wifi_networks.update(4, 9, password: nil)

      expect(Mitmachbox::Client).to have_received(:patch) do |url, **options|
        expect(url).to eq("https://box.test/api/manage/v1/orgs/1/assignments/4/wifi-networks/9")
        expect(options[:body]).to eq('{"password":null}')
      end
    end
  end
end
