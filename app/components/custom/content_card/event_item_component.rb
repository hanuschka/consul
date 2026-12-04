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

    def ends_at
      projekt_event.end_datetime
    end

    def date_text(time)
      l(time.to_date, format: :long)
    end

    def clock_text(time)
      time.strftime("%H:%M")
    end

    def moment_text(time)
      t("custom.content_cards.events.time.at", date: date_text(time), time: clock_text(time))
    end

    # A day is written once: "10. Dezember 2026, 17:00–19:00 Uhr".
    def time_text
      text =
        if ends_at.blank?
          moment_text(starts_at)
        elsif ends_at.to_date == starts_at.to_date
          t("custom.content_cards.events.time.same_day",
            date: date_text(starts_at), from: clock_text(starts_at), to: clock_text(ends_at))
        else
          t("custom.content_cards.events.time.range", from: moment_text(starts_at), to: moment_text(ends_at))
        end

      if ends_at.blank? && projekt_event.open_ended?
        text = "#{text} (#{projekt_event.class.human_attribute_name(:open_ended)})"
      end

      text
    end

    def weblink_url
      @weblink_url ||= projekt_event.weblink_url
    end
end
