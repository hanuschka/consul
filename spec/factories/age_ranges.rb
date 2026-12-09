FactoryBot.define do
  factory :age_range do
    sequence(:name) { |n| "Age range #{n}" }
    min_age { nil }
    max_age { nil }
    only_for_stats { false }
  end
end
