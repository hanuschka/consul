require "rails_helper"

describe Geocoding::Address do
  let(:address) { build(:geocoding_address, street: "Rathausplatz", house_number: "1") }

  it "is valid with an official id, a street, a house number and coordinates" do
    expect(address).to be_valid
  end

  it "keeps the official id unique" do
    create(:geocoding_address, oid: "ADDR000001")

    expect(build(:geocoding_address, oid: "ADDR000001")).not_to be_valid
  end

  it "refuses coordinates outside the globe" do
    expect(build(:geocoding_address, latitude: 91)).not_to be_valid
    expect(build(:geocoding_address, longitude: 181)).not_to be_valid
  end

  it "fills a lower-case search text of street, house number, postcode and place" do
    address.house_number = "12a"
    address.valid?

    expect(address.search_text).to eq "rathausplatz 12a 12345 musterstadt"
  end

  it "reads as one line" do
    expect(address.label).to eq "Rathausplatz 1, 12345 Musterstadt"
  end

  it "gives the parts the stored address of a pin is composed from" do
    expect(Geocoding::ApproximateAddress.call(address.geocoder_data["address"]))
      .to eq "Rathausplatz 1, 12345 Musterstadt"
    expect(address.geocoder_data).to include("lat" => "51.5", "lon" => "10.25")
  end
end
