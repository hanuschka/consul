require "rails_helper"

describe PointOfInterestPinSerializer do
  let(:phase) { create(:point_of_interest_phase) }
  let(:pin) do
    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), created_by_staff: true,
      map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }
    )
  end

  def enable(key)
    phase.settings.find_by!(key: key).update!(value: "active")
  end

  it "returns thumbs up and thumbs down counts" do
    enable("feature.general.pin_ratings")
    pin.rate!(create(:user), "up")
    pin.rate!(create(:user), "down")

    expect(PointOfInterestPinSerializer.new(pin.reload).serialize).to include(rating_up: 1, rating_down: 1)
  end

  it "returns no thumbs down count when only thumbs up is offered" do
    enable("feature.general.pin_ratings")
    enable("feature.general.pin_ratings_up_only")

    expect(PointOfInterestPinSerializer.new(ProjektPointOfInterestPin.find(pin.id)).serialize)
      .to include(rating_up: 0, rating_down: nil)
  end
end
