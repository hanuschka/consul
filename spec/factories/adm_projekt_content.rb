FactoryBot.define do
  factory :adm_milestone_status, class: "Milestone::Status" do
    sequence(:name) { |n| "Adm milestone status #{n}" }
    description { "Handled by the administration" }
  end

  factory :adm_progress_bar, class: "ProgressBar" do
    progressable { create(:notification_milestone_phase) }
    kind { :secondary }
    percentage { 40 }
    title { "Construction progress" }
  end

  factory :adm_projekt_question, class: "ProjektQuestion" do
    projekt_phase { create(:notification_question_phase) }
    association :author, factory: :user
    title { "Which topic matters most?" }
  end

  factory :adm_projekt_argument, class: "ProjektArgument" do
    projekt_phase { create(:notification_argument_phase) }
    sequence(:name) { |n| "Maria Schmidt #{n}" }
    party { "Green Party" }
    pro { true }
    position { "Bike paths strengthen mobility" }
    note { "More people would cycle to work." }
  end
end
