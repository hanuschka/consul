require "rails_helper"

describe MapLocations::CardImageJob do
  let(:map_location) { create(:map_location) }

  it "builds the image of the card for the place" do
    MapLocations::CardImageJob.perform_now(map_location.id)

    expect(MapLocations::CardImageService).to have_received(:call).with(map_location: map_location)
  end

  it "does nothing for a place that is gone" do
    MapLocations::CardImageJob.perform_now(0)

    expect(MapLocations::CardImageService).not_to have_received(:call)
  end
end
