require "rails_helper"

describe "Address search of the maps", type: :request do
  def search(query)
    get geocoding_addresses_path(query: query), headers: { "Accept" => "application/json" }
    JSON.parse(response.body)
  end

  it "returns matching addresses as label and coordinates, also to visitors without an account" do
    create(:geocoding_address, street: "Rathausplatz", house_number: "1", latitude: 51.5, longitude: 10.25)

    expect(search("Rathausp 1")).to eq [{ "label" => "Rathausplatz 1, 12345 Musterstadt",
                                          "lat" => 51.5, "lng" => 10.25 }]
    expect(response).to have_http_status(:ok)
  end

  it "returns nothing for unknown input and without imported addresses" do
    expect(search("Rathausplatz 1")).to eq []

    create(:geocoding_address, street: "Rathausplatz", house_number: "1")

    expect(search("Unbekannter Weg")).to eq []
  end
end
