require "rails_helper"

describe Geocoding::AddressLookup do
  let!(:town_hall) do
    create(:geocoding_address, street: "Rathausplatz", house_number: "1", latitude: 51.5, longitude: 10.25)
  end
  let!(:eleven) do
    create(:geocoding_address, street: "Rathausplatz", house_number: "11",
                               latitude: 51.5003, longitude: 10.2503)
  end
  let!(:market) do
    create(:geocoding_address, street: "Marktstraße", house_number: "4a", postcode: "12346",
                               latitude: 51.51, longitude: 10.26)
  end

  describe ".available?" do
    it "is true once addresses are imported" do
      expect(described_class).to be_available
    end

    it "is false without addresses" do
      Geocoding::Address.delete_all

      expect(described_class).not_to be_available
    end
  end

  describe ".search" do
    it "finds the address of a street and house number first" do
      expect(described_class.search("Rathausplatz 1").first).to eq town_hall
    end

    it "takes partial input" do
      expect(described_class.search("Rathausp 1")).to eq [town_hall, eleven]
      expect(described_class.search("markt 4")).to eq [market]
    end

    it "narrows by postcode" do
      expect(described_class.search("Marktstraße 12346")).to eq [market]
      expect(described_class.search("Marktstraße 12345")).to be_empty
    end

    it "finds nothing for unknown or empty input" do
      expect(described_class.search("Unbekannter Weg")).to be_empty
      expect(described_class.search("  ")).to be_empty
    end

    it "limits the results" do
      expect(described_class.search("Rathausplatz", limit: 1).size).to eq 1
    end
  end

  describe ".nearest" do
    it "gives the address of the building a pin is placed on" do
      expect(described_class.nearest(51.50001, 10.25001)).to eq town_hall
    end

    it "gives the closer of two addresses" do
      expect(described_class.nearest(51.50025, 10.25025)).to eq eleven
    end

    it "gives no address where none lies within 50 metres" do
      expect(described_class.nearest(51.505, 10.255)).to be_nil
    end
  end
end
