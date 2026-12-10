# frozen_string_literal: true

# Events in their short form (ShortItemComponent) as one card with a row each.
class Projekts::ProjektEvents::ShortListComponent < ApplicationComponent
  attr_reader :projekt_events

  def initialize(projekt_events:, heading_level: 3)
    @projekt_events = projekt_events
    @heading_level = heading_level
  end

  def render?
    projekt_events.any?
  end

  def call
    tag.ul(class: "dt-event-shorts") do
      safe_join(projekt_events.map do |projekt_event|
        render Projekts::ProjektEvents::ShortItemComponent.new(projekt_event: projekt_event,
                                                               heading_level: @heading_level)
      end)
    end
  end
end
