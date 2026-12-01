require "rails_helper"

describe Offers::OverviewMapService do
  def pin(offer, latitude, longitude)
    offer.create_map_location!(
      latitude: 1.0, longitude: 1.0, zoom: 10, skip_masterportal_geocoding: true,
      features: { type: "FeatureCollection",
                  features: [{ type: "Feature", geometry: { type: "Point", coordinates: [longitude, latitude] },
                               properties: {} }] }
    )
    offer
  end

  it "shows a marker for every offer of the filtered result that has a pin" do
    north = create(:offer_category, :social_area, name: "Nord")
    shown = pin(create(:offer, title: "Schwimmen", categories: [create(:offer_category, :offer_type), north]),
                50.9, 11.6)
    pin(create(:offer, title: "Lesecafé"), 50.8, 11.5)
    create(:offer, title: "Online-Kurs", categories: [create(:offer_category, :offer_type), north])

    scope = OffersQuery.new(Offer.all, social_area: [north.id]).call
    map = described_class.new(scope)

    expect(map.markers[:features].map { |feature| feature[:properties][:id] }).to eq [shown.id]
    expect(map.markers[:features].first[:geometry][:coordinates]).to eq [11.6, 50.9]
    expect(map.center).to eq(latitude: 50.9, longitude: 11.6)
  end

  it "gives every marker what its popup shows: kinds of offer and provider" do
    course = create(:offer_category, :offer_type, name: "Kurs")
    provider = create(:offer_provider, name: "Stadtbibliothek")
    pin(create(:offer, title: "Lesecafé", provider: provider,
                       categories: [course, create(:offer_category, :social_area)]), 50.9, 11.6)
    pin(create(:offer, title: "Malkurs"), 50.8, 11.5)

    properties = described_class.new(Offer.all).markers[:features].to_h do |feature|
      [feature[:properties][:title], feature[:properties]]
    end

    expect(properties["Lesecafé"]).to include(offer_types: ["Kurs"], provider: "Stadtbibliothek")
    expect(properties["Malkurs"]).not_to have_key(:provider)
  end

  it "frames all markers when there are several" do
    pin(create(:offer), 50.9, 11.6)
    pin(create(:offer), 50.8, 11.5)

    map = described_class.new(Offer.all)

    expect(map.bounds).to eq(south: 50.8, west: 11.5, north: 50.9, east: 11.6)
    expect(map.center).to be_nil
  end

  it "has nothing to show without pinned offers" do
    create(:offer)

    expect(described_class.new(Offer.all).show?).to be false
  end

  it "stays on the page without markers when only offers outside the filtered result have a pin" do
    pin(create(:offer, title: "Lesecafé"), 50.8, 11.5)
    online = create(:offer, title: "Online-Kurs")

    map = described_class.new(Offer.where(id: online.id), all_offers: Offer.all)

    expect(map.show?).to be true
    expect(map.markers[:features]).to be_empty
    expect(map.bounds).to be_nil
    expect(map.center).to be_nil
  end

  it "has nothing to show when no offer at all has a pin" do
    online = create(:offer, title: "Online-Kurs")

    expect(described_class.new(Offer.where(id: online.id), all_offers: Offer.all).show?).to be false
  end
end
