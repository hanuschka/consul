FactoryBot.define do
  factory :notification_event_phase, parent: :projekt_phase, class: "ProjektPhase::EventPhase" do
    type { "ProjektPhase::EventPhase" }
  end

  factory :notification_livestream_phase, parent: :projekt_phase, class: "ProjektPhase::LivestreamPhase" do
    type { "ProjektPhase::LivestreamPhase" }
  end

  factory :notification_question_phase, parent: :projekt_phase, class: "ProjektPhase::QuestionPhase" do
    type { "ProjektPhase::QuestionPhase" }
  end

  factory :notification_argument_phase, parent: :projekt_phase, class: "ProjektPhase::ArgumentPhase" do
    type { "ProjektPhase::ArgumentPhase" }
  end

  factory :notification_milestone_phase, parent: :projekt_phase, class: "ProjektPhase::MilestonePhase" do
    type { "ProjektPhase::MilestonePhase" }
  end

  factory :notification_projekt_notification_phase, parent: :projekt_phase,
                                                    class: "ProjektPhase::ProjektNotificationPhase" do
    type { "ProjektPhase::ProjektNotificationPhase" }
  end

  factory :notification_debate_phase, parent: :projekt_phase, class: "ProjektPhase::DebatePhase" do
    type { "ProjektPhase::DebatePhase" }
  end

  factory :notification_projekt_notification, class: "ProjektNotification" do
    projekt_phase { create(:notification_projekt_notification_phase) }
    title { "Roadworks start on Monday" }
    body { "The first stretch of the street will be closed." }
  end

  factory :notification_livestream, class: "ProjektLivestream" do
    projekt_phase { create(:notification_livestream_phase) }
    url { "https://example.org/stream" }
    title { "Live from the town hall" }
    starts_at { 1.day.from_now }
  end

  factory :notification_milestone, class: "Milestone" do
    milestoneable { create(:notification_milestone_phase) }
    publication_date { Date.current }
    title { "Planning approved" }
    description { "The council approved the plan." }
  end

  factory :notification_debate, class: "Debate" do
    projekt_phase { create(:notification_debate_phase) }
    association :author, factory: :user
    title { "Future of the market square" }
    description { "Should the market square become car free?" }
    resource_terms { "1" }
  end

  factory :notification_topic, class: "Topic" do
    community { Community.create! }
    association :author, factory: :user
    title { "Ideas for the playground" }
    description { "Please share what the playground needs." }
  end

  factory :notification_proposal_notification, class: "ProposalNotification" do
    proposal
    association :author, factory: :user
    title { "New date for the meeting" }
    body { "We moved the meeting to Thursday." }
  end
end
