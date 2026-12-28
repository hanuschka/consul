FactoryBot.define do
  factory :geocoding_address, class: "Geocoding::Address" do
    sequence(:oid) { |n| "ADDR#{n.to_s.rjust(6, "0")}" }
    street { "Rathausplatz" }
    sequence(:house_number) { |n| n.to_s }
    postcode { "12345" }
    place { "Musterstadt" }
    latitude { 51.5 }
    longitude { 10.25 }
  end
end
