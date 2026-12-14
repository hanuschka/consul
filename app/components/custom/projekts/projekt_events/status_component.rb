# frozen_string_literal: true

# Where an event stands for the visitor, as one short chip: it is over, the visitor is
# registered, it is fully booked, places are left, or a registration is asked for. Nothing
# where none of this applies (projekt_event_status_kind). The form itself is on the page of
# the event.
#
# The answer to a registration replaces every chip of the event on the page
# (projekt_event_registrations/refresh.js.erb finds them by data-projekt-event-status).
class Projekts::ProjektEvents::StatusComponent < ApplicationComponent
  ICONS = {
    past: "fas fa-history",
    own_confirmed: "fas fa-check",
    own_waitlisted: "fas fa-hourglass-half",
    own_pending_confirmation: "far fa-envelope",
    full: "fas fa-user-clock",
    spots: "fas fa-users",
    registration: "fas fa-user-plus"
  }.freeze

  attr_reader :projekt_event

  def initialize(projekt_event:)
    @projekt_event = projekt_event
  end

  def render?
    kind.present?
  end

  def call
    tag.span(class: "dt-event-status", data: { projekt_event_status: projekt_event.id, kind: kind }) do
      safe_join([tag.i(class: ICONS[kind], aria: { hidden: true }), tag.span(text)])
    end
  end

  private

    def kind
      @kind ||= helpers.projekt_event_status_kind(projekt_event)
    end

    def text
      if kind == :spots
        t("custom.projekt_events.status.spots", count: projekt_event.spots_available)
      else
        t("custom.projekt_events.status.#{kind}")
      end
    end
end
