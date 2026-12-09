FactoryBot.define do
  factory :projekt_phase_stat_question do
    association :projekt_phase, factory: :proposal_phase
    sequence(:question) { |n| "Question number #{n}?" }
    answer { "<p>Answer text</p>" }
    status { :completed }
  end
end
