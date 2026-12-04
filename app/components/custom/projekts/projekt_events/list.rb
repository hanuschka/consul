# frozen_string_literal: true

class Projekts::ProjektEvents::List < ApplicationComponent
  attr_reader :projekt_events

  # filtered: whether the list shows a selection (the events page with a filter chosen).
  def initialize(projekt_events:, show_projekt_link: false, filtered: false)
    @projekt_events = projekt_events
    @show_projekt_link = show_projekt_link
    @filtered = filtered
  end

  def event_component_class
    @event_component_class ||=
      if Setting.new_design_enabled?
        Projekts::ProjektEvents::ListItemNewComponent
      else
        Projekts::ProjektEvents::ListItem
      end
  end
end
