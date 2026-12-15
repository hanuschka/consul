# frozen_string_literal: true

# Code review note: Current is scoped to a web request, but outside one its
# lifetime differs by how the work runs. Values may outlive the data they
# were read from or carry over between jobs, so caches kept here
# occasionally serve stale results outside a request.
class Current < ActiveSupport::CurrentAttributes
  attribute :visible_projekt_ids

  # The API client (ApiClient or InternalApiClient) changing configuration in
  # this request, written onto every audit row as its comment.
  attribute :api_client

  attribute :site_customization_images
  attribute :content_card_projekt_buckets
  attribute :multiple_registered_address_cities
  attribute :registered_address_first_city_names

  # Ids of the projekts whose content blocks changed while an API bulk write
  # or a projekt copy ran. Set and cleared by Api::ProjektsController and
  # Projekts::Copying::CopyRunner around that write, which touch and reindex
  # each projekt once afterwards instead of once per written block. While it
  # is set, SiteCustomization::ContentBlock records its projekt here rather
  # than touching and reindexing it, and SiteCustomization::Page leaves the
  # reindex to that one run as well.
  attribute :content_block_touched_projekt_ids

  # Whether a WhatsApp assistant turn is running in this job. Set by
  # Whatsapp::AiAssistant::RouterService and read by
  # Whatsapp::AiAssistant::ContinueConversationService, which must not start a turn
  # from inside one — see the note there. It sits here rather than travelling as an
  # argument because what reads it is several services below what sets it, and none of
  # those has any other reason to know a model is involved at all.
  attribute :whatsapp_assistant_turn_running

  # Whether a tool of the running WhatsApp assistant turn has already sent the
  # ballot's next message — the next question, the closing of the vote, or why an
  # answer could not be taken. Set by the tools that record a typed ballot answer
  # and read by Whatsapp::Inbound::ProcessMessageService, which otherwise puts the
  # owed question again after every turn taken in the middle of a ballot and would
  # send the same question twice.
  attribute :whatsapp_ballot_message_sent_in_turn

  # The records one WhatsApp message's pills point at, read at once while the
  # message is built — set and cleared by
  # Whatsapp::AssistantActions.with_records_preloaded around that one build. Here
  # rather than an argument because the readers sit three calls below every tool
  # that builds pills, and none of those calls has any other use for it.
  attribute :whatsapp_pill_records

  # A poll's root questions with everything a ballot walk reads from them, by poll
  # id — loaded once per request or job by
  # Polls::BallotTraversalQuery.cached_root_questions, because one WhatsApp turn
  # walks the same ballot several times and each walk loaded them again.
  attribute :ballot_root_questions

  # The one proposal or projekt the running WhatsApp turn is about — found by name,
  # opened from a row, supported, published, followed — set by the tools and taps
  # that surface it and read by Whatsapp::StatePills when the reply goes out. Here
  # because a turn is one job, so the focus ends with it and the next message
  # cannot inherit pills for something it is not about.
  attribute :whatsapp_pill_focus
end
