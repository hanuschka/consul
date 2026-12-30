# frozen_string_literal: true

class Projekts::ProjektEvents::List < ApplicationComponent
  attr_reader :projekt_events

  # filtered:       whether the list shows a selection (the events page with a filter chosen).
  # group_by_month: a heading above the cards of each month (the list of all events)
  def initialize(projekt_events:, show_projekt_link: false, filtered: false, group_by_month: false)
    @projekt_events = projekt_events
    @show_projekt_link = show_projekt_link
    @filtered = filtered
    @group_by_month = group_by_month
  end

  def group_by_month?
    @group_by_month && Setting.new_design_enabled?
  end

  # The months in the order of the list (coming events forwards, past ones backwards).
  def months
    projekt_events.to_a.chunk { |event| event.datetime.to_date.beginning_of_month }.to_a
  end

  def month_id(month)
    "dt-event-month-#{month.strftime("%Y-%m")}"
  end

  def month_name(month)
    l(month, format: "%B %Y")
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
