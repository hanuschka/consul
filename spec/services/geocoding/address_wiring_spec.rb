require "rails_helper"

describe "Address lookups from the own address table" do
  def pin_at(latitude, longitude)
    features = MapLocation.point_feature_collection(latitude: latitude, longitude: longitude)
    create(:map_location, latitude: latitude, longitude: longitude, skip_masterportal_geocoding: false,
                          features: features)
  end

  context "with imported addresses" do
    let!(:town_hall) do
      create(:geocoding_address, street: "Rathausplatz", house_number: "1", latitude: 51.5, longitude: 10.25)
    end

    before { allow(Geocoder).to receive(:search).and_raise("no request to an outside geocoder") }

    it "searches the table" do
      expect(Geocoding::LocalSearchService.call(query: "Rathausplatz 1")).to eq [town_hall]
    end

    it "gives a pin on a building the address of that building" do
      pin = pin_at(51.50001, 10.25001)

      expect(pin.reload.approximated_address).to eq "Rathausplatz 1, 12345 Musterstadt"
      expect(pin.geocoder_data.dig("address", "road")).to eq "Rathausplatz"
    end

    it "saves a pin far from every address without an address and without an error" do
      pin = pin_at(51.6, 10.4)

      expect(pin.reload.approximated_address).to be_nil
      expect(pin.geocoder_data).to eq({})
    end

    it "names a poll map point by the nearest address" do
      expect(Polls::MapPointAddress.new(latitude: 51.50001, longitude: 10.25001).call)
        .to eq "Rathausplatz 1, 12345 Musterstadt"
      expect(Polls::MapPointAddress.new(latitude: 51.6, longitude: 10.4).call).to be_nil
    end
  end

  context "without imported addresses" do
    it "asks the geocoder as before" do
      result = double(address: "Somewhere", coordinates: [51.5, 10.25], data: {})
      allow(Geocoder).to receive(:search).and_return([result])

      expect(Geocoding::LocalSearchService.call(query: "Rathausplatz 1")).to eq [result]
      expect(Geocoder).to have_received(:search)
    end
  end
end
