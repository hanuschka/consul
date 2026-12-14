require "rails_helper"

describe MapLocation do
  describe "#get_approximated_address" do
    let(:map_location) { build(:map_location) }

    def approximated_address(geocoder_data)
      map_location.geocoder_data = geocoder_data
      map_location.send(:get_approximated_address)
    end

    it "builds the address from the geocoder's address parts" do
      data = { "address" => { "road" => "Hauptstraße", "house_number" => "1",
                              "postcode" => "49074", "city" => "Osnabrück" }}

      expect(approximated_address(data)).to eq("Hauptstraße 1, 49074 Osnabrück")
    end

    it "returns nothing for a geocoder response that carries no address" do
      # Nominatim answers a coordinate it cannot resolve with an error payload,
      # which is present but has no address to read.
      expect(approximated_address("error" => "Unable to geocode")).to be_nil
    end

    it "returns nothing when the geocoder returned nothing at all" do
      expect(approximated_address(nil)).to be_nil
      expect(approximated_address({})).to be_nil
    end
  end

  describe "image of the map for the proposal card" do
    def pin(longitude, latitude)
      {
        "type" => "FeatureCollection",
        "features" => [{
          "type" => "Feature",
          "properties" => {},
          "geometry" => { "type" => "Point", "coordinates" => [longitude, latitude] }
        }]
      }
    end

    before { allow(MapLocations::CardImageJob).to receive(:perform_later) }

    it "is built when the place of a proposal is set and again when it moves" do
      map_location = create(:map_location, mappable: create(:proposal), features: pin(11.5755, 48.1372))

      expect(MapLocations::CardImageJob).to have_received(:perform_later).with(map_location.id).once

      map_location.update!(features: pin(11.58, 48.14))

      expect(MapLocations::CardImageJob).to have_received(:perform_later).with(map_location.id).twice
    end

    it "is left alone when the place stays where it is" do
      map_location = create(:map_location, mappable: create(:proposal), features: pin(11.5755, 48.1372))

      map_location.update!(zoom: 14)

      expect(MapLocations::CardImageJob).to have_received(:perform_later).once
    end

    it "is built for ideas, deficiency reports and budget investments as well" do
      idea = create(:map_location, mappable: create(:idea), features: pin(11.5755, 48.1372))
      report = create(:deficiency_report).map_location
      investment = create(:map_location, mappable: create(:budget_investment), features: pin(11.5755, 48.1372))

      report.update!(features: pin(11.58, 48.14))

      [idea, report, investment].each do |map_location|
        expect(MapLocations::CardImageJob).to have_received(:perform_later).with(map_location.id).at_least(:once)
      end
    end

    it "is not built for what shows no card" do
      create(:map_location, features: pin(11.5755, 48.1372))

      expect(MapLocations::CardImageJob).not_to have_received(:perform_later)
    end

    it "knows the places that were set before the cards showed them" do
      with_crop = create(:map_location, mappable: create(:proposal), features: pin(11.5755, 48.1372))
      without_crop = create(:map_location, mappable: create(:idea), features: pin(11.5755, 48.1372))
      no_card = create(:map_location, features: pin(11.5755, 48.1372))

      with_crop.card_image.attach(io: StringIO.new("map"), filename: "map.jpg", content_type: "image/jpeg")

      expect(MapLocation.missing_card_image).to include(without_crop)
      expect(MapLocation.missing_card_image).not_to include(with_crop, no_card)
    end
  end
end
