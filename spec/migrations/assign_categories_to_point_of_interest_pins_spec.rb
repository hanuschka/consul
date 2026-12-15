require "rails_helper"
require Rails.root.join("db/migrate/20261215160000_assign_categories_to_point_of_interest_pins")

describe AssignCategoriesToPointOfInterestPins do
  let(:migration) { AssignCategoriesToPointOfInterestPins.new }
  let(:phase) { create(:point_of_interest_phase) }
  let(:other_phase) { create(:point_of_interest_phase) }
  let!(:crossing) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Überquerung",
                                           color: "#004a83", icon: "road")
  end
  let!(:view) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Sicht", color: "#4e8f2b", icon: "eye")
  end

  before { allow_any_instance_of(MapLocation).to receive(:update_geocoder_data) }

  def pin_in(target_phase, category_name: nil, category: nil)
    properties = category_name ? { "feature_category_name" => category_name } : {}
    features = { "type" => "FeatureCollection",
                 "features" => [{ "type" => "Feature", "properties" => properties,
                                  "geometry" => { "type" => "Point", "coordinates" => [8.04, 52.27] }}] }

    target_phase.projekt_point_of_interest_pins.create!(
      author: create(:user), projekt_point_of_interest_category: category,
      map_location_attributes: { latitude: 52.27, longitude: 8.04, zoom: 15, features: features }
    )
  end

  def run
    ActiveRecord::Migration.suppress_messages { migration.assign_categories }
  end

  it "assigns citizen pins to the category whose name they were set with" do
    pin = pin_in(phase, category_name: "Sicht")

    run

    expect(pin.reload.projekt_point_of_interest_category).to eq view
  end

  it "keeps pins that already have a category" do
    pin = pin_in(phase, category_name: "Sicht", category: crossing)

    run

    expect(pin.reload.projekt_point_of_interest_category).to eq crossing
  end

  it "leaves pins alone whose name matches no category of their own phase" do
    ProjektPointOfInterestCategory.create!(projekt_phase: other_phase, name: "Licht",
                                           color: "#000000", icon: "sun")
    unknown = pin_in(phase, category_name: "Licht")
    without_name = pin_in(phase)

    run

    expect(unknown.reload.projekt_point_of_interest_category).to be_nil
    expect(without_name.reload.projekt_point_of_interest_category).to be_nil
  end

  it "does nothing more when it runs a second time" do
    pin = pin_in(phase, category_name: "Überquerung")

    2.times { run }

    expect(pin.reload.projekt_point_of_interest_category).to eq crossing
  end
end
