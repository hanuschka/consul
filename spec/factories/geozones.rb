FactoryBot.define do
  factory :geozone do
    sequence(:name) { |n| "Geozone #{n}" }
    postal_codes { nil }
  end
end
