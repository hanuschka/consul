# frozen_string_literal: true

# The registration for an event, on its page: how many places are left, the registrations
# of the visitor with the way to cancel each, and the form. The answer of the server
# replaces the whole block (projekt_event_registrations/refresh.js.erb), so the block
# carries what just happened as a notice or an alert.
class Projekts::ProjektEvents::RegistrationComponent < ApplicationComponent
  attr_reader :projekt_event, :notice, :alert

  delegate :current_user, :own_projekt_event_registrations, :projekt_event_spots_text, to: :helpers

  # The id the page links to and the answer of the server looks for.
  def self.dom_id_for(projekt_event)
    "projekt-event-registration-#{projekt_event.id}"
  end

  def initialize(projekt_event:, notice: nil, alert: nil)
    @projekt_event = projekt_event
    @notice = notice
    @alert = alert
  end

  def render?
    helpers.projekt_event_registration_shown?(projekt_event)
  end

  def block_id
    self.class.dom_id_for(projekt_event)
  end

  def title_id
    "#{block_id}-title"
  end

  def registrations
    @registrations ||= own_projekt_event_registrations(projekt_event).to_a
  end

  # Once the event has begun nobody registers any more.
  def open?
    !projekt_event.started?
  end

  # A closed registration without one of the visitor has nothing below its head.
  def body?
    open? || registrations.any? || notice.present? || alert.present?
  end

  def subline
    if !open?
      t("custom.projekt_events.registration.closed")
    elsif projekt_event.fully_booked?
      t("custom.projekt_events.registration.fully_booked_waitlist")
    else
      projekt_event_spots_text(projekt_event)
    end
  end

  def submit_text
    if projekt_event.fully_booked?
      t("custom.projekt_events.registration.join_waitlist")
    else
      # Not "Anmelden": the head of the page signs in with that word.
      t("custom.projekt_events.registration.submit")
    end
  end

  # What happens with the details, right above the button that sends them.
  def privacy_note
    t("custom.projekt_events.registration.privacy_html",
      link: link_to(t("custom.projekt_events.registration.privacy_link"), "/privacy"))
  end

  # Who is registered takes the date along into the own calendar.
  def ical?
    registrations.any? { |registration| registration.status == "confirmed" }
  end

  # The first registration is most likely the visitor's own; a further one is for somebody else.
  def prefill(attribute)
    current_user&.public_send(attribute) if registrations.empty?
  end

  def label_for(attribute)
    safe_join([t("custom.projekt_events.registration.#{attribute}"), " ",
               tag.span("*", class: "dt-detail-form--required", aria: { hidden: true })])
  end

  def cancel_path(registration)
    projekt_event_projekt_event_registration_path(projekt_event, registration)
  end
end
