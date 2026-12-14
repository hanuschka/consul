require "rails_helper"
require Rails.root.join("db/migrate/20261214120000_backfill_categories_of_point_of_interest_pins")

describe BackfillCategoriesOfPointOfInterestPins do
  let(:phase) { create(:point_of_interest_phase) }
  let!(:heat) { category(phase, "Hitze") }
  let!(:cool) { category(phase, "Kühle") }

  def category(projekt_phase, name)
    ProjektPointOfInterestCategory.create!(projekt_phase: projekt_phase, name: name,
                                           color: "#E41B18", icon: "temperature-high")
  end

  def marker(name)
    { "type" => "Feature",
      "geometry" => { "type" => "Point", "coordinates" => [7.78, 47.56] },
      "properties" => { "feature_color" => "#E41B18", "feature_category_name" => name }.compact }
  end

  # The previous citizen form kept the chosen category only on the marker of the map.
  def pin(*markers, features: nil, category: nil)
    pin = ProjektPointOfInterestPin.create!(projekt_phase: phase, author: create(:user),
                                            title: "Ort", projekt_point_of_interest_category: category)
    features ||= markers.empty? ? {} : { "type" => "FeatureCollection", "features" => markers }
    create(:map_location, mappable: pin, features: features)
    pin
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  it "gives a place the category named on its marker" do
    hot = pin(marker("Hitze"))
    shady = pin(marker("Kühle"), marker("Kühle"))

    migrate

    expect(hot.reload.projekt_point_of_interest_category).to eq heat
    expect(shady.reload.projekt_point_of_interest_category).to eq cool
  end

  it "reads a marker stored as a single feature" do
    hot = pin(features: marker("Hitze"))

    migrate

    expect(hot.reload.projekt_point_of_interest_category).to eq heat
  end

  it "leaves places alone whose marker names no category of their phase, or none at all" do
    other_phase = create(:point_of_interest_phase)
    category(other_phase, "Wasser")
    foreign = pin(marker("Wasser"))
    unnamed = pin(marker(nil))
    empty = pin
    mixed = pin(marker("Hitze"), marker("Kühle"))

    migrate

    expect([foreign, unnamed, empty, mixed].map { |p| p.reload.projekt_point_of_interest_category_id })
      .to eq [nil, nil, nil, nil]
  end

  it "leaves places alone whose marker name matches several categories of the phase" do
    category(phase, "Hitze")
    hot = pin(marker("Hitze"))

    migrate

    expect(hot.reload.projekt_point_of_interest_category_id).to be_nil
  end

  it "keeps a stored category, even when the marker names another one" do
    stored = pin(marker("Hitze"), category: cool)

    migrate

    expect(stored.reload.projekt_point_of_interest_category).to eq cool
  end

  it "changes nothing when run a second time" do
    hot = pin(marker("Hitze"))
    migrate
    hot.reload

    expect { migrate }.not_to change { hot.reload.attributes }
  end
end
