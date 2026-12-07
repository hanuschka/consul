FactoryBot.define do
  factory :whatsapp_account, class: "Whatsapp::Account" do
    sequence(:wa_id) { |n| "4915100000#{n.to_s.rjust(3, "0")}" }
    user
    state { "linked" }
    verified_at { Time.current }
    opt_in_at { Time.current }

    trait :opted_out do
      opt_out_at { Time.current }
    end

    trait :unverified do
      verified_at { nil }
      state { "link_pending" }
    end

    trait :unlinked do
      user { nil }
      state { "unlinked" }
      verified_at { nil }
    end

    trait :inside_service_window do
      last_inbound_at { 1.hour.ago }
    end
  end

  factory :whatsapp_conversation, class: "Whatsapp::Conversation" do
    association :whatsapp_account, factory: :whatsapp_account
  end

  factory :whatsapp_message, class: "Whatsapp::Message" do
    association :whatsapp_account, factory: :whatsapp_account
    direction { "outbound" }
    kind { "text" }
    body { "Hello" }
    sequence(:wa_message_id) { |n| "wamid.factory#{n}" }
    status { "sent" }

    trait :inbound do
      direction { "inbound" }
      status { nil }
    end

    trait :template do
      kind { "template" }
    end

    trait :failed do
      status { "failed" }
    end
  end

  factory :whatsapp_webhook_event, class: "Whatsapp::WebhookEvent" do
    payload { {} }
  end

  factory :whatsapp_notification_delivery, class: "Whatsapp::NotificationDelivery" do
    association :whatsapp_account, factory: :whatsapp_account
    projekt_phase
    kind { "deadline_approaching" }
    sent_at { Time.current }
  end
end
