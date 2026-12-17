# frozen_string_literal: true

# An event in its short form, for places with little room: the tile "Veranstaltungen" of the
# homepage and the events below a day of the calendar. A small calendar sheet, the title,
# weekday, time and place in one line and the chip of where the event stands. The whole
# row leads to the page of the event.
class Projekts::ProjektEvents::ShortItemComponent < ApplicationComponent
  attr_reader :projekt_event

  # heading_level: the level below the heading the list stands under.
  def initialize(projekt_event:, heading_level: 3)
    @projekt_event = projekt_event
    @heading_level = heading_level
  end

  private

    def heading_tag
      :"h#{@heading_level.to_i.clamp(2, 6)}"
    end

    def past?
      helpers.projekt_event_ended?(projekt_event)
    end

    def status
      @status ||= Projekts::ProjektEvents::StatusComponent.new(projekt_event: projekt_event)
    end
end
