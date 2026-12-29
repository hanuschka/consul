FactoryBot.define do
  factory :offer_category_group, class: "Offer::CategoryGroup" do
    sequence(:name) { |n| "Gruppe #{n}" }
  end

  factory :offer_category, class: "Offer::Category" do
    transient do
      key { "offer_type" }
    end

    sequence(:name) { |n| "Kategorie #{n}" }
    group do
      Offer::CategoryGroup.find_by(key: key) ||
        association(:offer_category_group,
                    key: key,
                    name: key.humanize,
                    required: key.in?(Offer::CategoryGroup::PREDEFINED_KEYS))
    end

    %w[offer_type target_group costs accessibility social_area].each do |group_key|
      trait group_key.to_sym do
        key { group_key }
      end
    end
  end

  factory :offer_provider, class: "Offer::Provider" do
    sequence(:name) { |n| "Anbieter #{n}" }
  end

  factory :offer do
    sequence(:title) { |n| "Angebot #{n}" }
    short_description { "<p>Kurzbeschreibung</p>" }

    after(:build) do |offer|
      Offer::CategoryGroup::PREDEFINED_KEYS.each do |key|
        next if offer.category_assignments.any? { |assignment| assignment.category&.group&.key == key }

        offer.category_assignments.build(category: create(:offer_category, key: key))
      end
    end
  end
end
