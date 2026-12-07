require "rails_helper"

describe Masterportal::Converters::PointOfInterestPinBuilder do
  let(:phase) { create(:point_of_interest_phase) }

  def masterportal_pin(**attributes)
    MasterportalPin.create!(
      { projekt_phase: phase, endpoint_url: "https://geo.example.org/oaf", collection_id: "wickelorte",
        external_id: "WO-1", title: "Rats-Apotheke", latitude: 50.928, longitude: 11.589 }.merge(attributes)
    )
  end

  it "builds a staff pin that saves with a long description" do
    source = masterportal_pin(description: "a" * 400)
    pin = Masterportal::Converters::PointOfInterestPinBuilder.call(masterportal_pin: source)

    expect(pin.created_by_staff).to be true
    expect(pin.save).to be true
  end
end
