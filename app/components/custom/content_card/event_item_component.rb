# frozen_string_literal: true

# One event in the tile "Veranstaltungen" of the homepage: a compact row with the day as a
# calendar sheet, title, time, place and projekt. Description and details of accessibility
# stay with the full list of events.
class ContentCard::EventItemComponent < ApplicationComponent
  delegate :current_user, to: :helpers

  attr_reader :projekt_event

  def initialize(projekt_event:)
    @projekt_event = projekt_event
  end

  private

    def projekt
      projekt_event.projekt
    end

    def starts_at
      projekt_event.datetime
    end

    def time_text
      helpers.projekt_event_time_text(projekt_event)
    end

    def status
      @status ||= Projekts::ProjektEvents::StatusComponent.new(projekt_event: projekt_event)
    end

    def weblink_url
      @weblink_url ||= projekt_event.weblink_url
    end
end
