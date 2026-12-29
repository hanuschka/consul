# What every place that shows an event says the same way: when it takes place, how many
# places are left and which registrations belong to the visitor.
module ProjektEventsHelper
  # A day is written once, with its weekday: "Do., 10. Dezember 2026, 17:00–19:00 Uhr".
  def projekt_event_time_text(projekt_event)
    starts_at = projekt_event.datetime
    ends_at = projekt_event.end_datetime

    text =
      if ends_at.blank?
        projekt_event_moment_text(starts_at)
      elsif ends_at.to_date == starts_at.to_date
        t("custom.content_cards.events.time.same_day", date: projekt_event_date_text(starts_at),
                                                       from: starts_at.strftime("%H:%M"),
                                                       to: ends_at.strftime("%H:%M"))
      else
        t("custom.content_cards.events.time.range", from: projekt_event_moment_text(starts_at),
                                                    to: projekt_event_moment_text(ends_at))
      end

    if ends_at.blank? && projekt_event.open_ended?
      text = "#{text} (#{ProjektEvent.human_attribute_name(:open_ended)})"
    end

    text
  end

  # The same as a date machines read: screen readers, translators and search engines.
  def projekt_event_time_tag(projekt_event)
    tag.time(projekt_event_time_text(projekt_event), datetime: projekt_event.datetime.iso8601)
  end

  # What shows the event: its photo, else the picture of its project (as on its page and
  # on every tile), else nothing.
  def projekt_event_picture(projekt_event)
    projekt = projekt_event.projekt

    if show_image_thumbnail?(projekt_event)
      projekt_event.image
    elsif projekt.present? && show_image_thumbnail?(projekt)
      projekt.image
    end
  end

  # The address of that picture in the size a shared link shows; nil without one.
  def projekt_event_picture_path(projekt_event)
    picture = projekt_event_picture(projekt_event)
    return if picture.blank?

    polymorphic_path(picture.variant(:projekt_image))
  rescue ArgumentError, URI::InvalidURIError, ActiveStorage::InvariableError
    nil
  end

  # The event for search engines (schema.org Event): its title, day, place and picture.
  def projekt_event_json_ld(projekt_event, url:, image_url: nil)
    data = {
      "@context": "https://schema.org",
      "@type": "Event",
      name: projekt_event.title,
      startDate: projekt_event.datetime.iso8601,
      endDate: projekt_event.end_datetime&.iso8601,
      description: strip_tags(projekt_event.description.to_s).squish.truncate(500).presence,
      url: url,
      image: image_url,
      eventStatus: "https://schema.org/EventScheduled",
      location: ({ "@type": "Place", name: projekt_event.location, address: projekt_event.location } if projekt_event.location.present?),
      organizer: ({ "@type": "Organization", name: Setting["org_name"], url: root_url } if Setting["org_name"].present?)
    }.compact

    tag.script(json_escape(data.to_json).html_safe, type: "application/ld+json")
  end

  # Up to three events of the same project still to come, below the page of an event.
  def projekt_event_more_of_projekt(projekt_event, limit: 3)
    ProjektEvent.with_active_projekt
                .where(projekt_id: projekt_event.projekt_id)
                .where.not(id: projekt_event.id)
                .where("COALESCE(projekt_events.end_datetime, projekt_events.datetime) >= ?", Time.current)
                .reorder("projekt_events.datetime ASC")
                .limit(limit)
  end

  # Beside a calendar sheet the day is already there: "Do., 17:00–19:00 Uhr". The sheet is
  # hidden from screen readers, so this stands for the eye only and the long form for them.
  def projekt_event_short_time_text(projekt_event)
    starts_at = projekt_event.datetime
    ends_at = projekt_event.end_datetime

    if ends_at.blank?
      t("custom.projekt_events.short.at", weekday: projekt_event_weekday(starts_at),
                                          time: starts_at.strftime("%H:%M"))
    elsif ends_at.to_date == starts_at.to_date
      t("custom.projekt_events.short.same_day", weekday: projekt_event_weekday(starts_at),
                                                from: starts_at.strftime("%H:%M"),
                                                to: ends_at.strftime("%H:%M"))
    else
      t("custom.projekt_events.short.range", from_weekday: projekt_event_weekday(starts_at),
                                             from: starts_at.strftime("%H:%M"),
                                             to_weekday: projekt_event_weekday(ends_at),
                                             to: ends_at.strftime("%H:%M"))
    end
  end

  # "12 von 40 Plätzen verfügbar" or "Ausgebucht"; nothing without a limit.
  def projekt_event_spots_text(projekt_event)
    return unless projekt_event.attendee_limit?

    if projekt_event.fully_booked?
      t("custom.projekt_events.registration.fully_booked")
    else
      t("custom.projekt_events.registration.spots_available",
        available: projekt_event.spots_available, total: projekt_event.max_attendees)
    end
  end

  # The registrations of the visitor: those of the account, for a guest those of this session.
  def own_projekt_event_registrations(projekt_event)
    if current_user
      projekt_event.registrations_by(current_user).order(:id)
    else
      ids = Array(session[:registered_registration_ids])
      return ProjektEventRegistration.none if ids.empty?

      projekt_event.projekt_event_registrations.where(id: ids).order(:id)
    end
  end

  # A visitor with several registrations reads the one that says most.
  OWN_REGISTRATION_STATUSES = %w[confirmed waitlisted pending_confirmation].freeze

  # Where the event stands for the visitor (Projekts::ProjektEvents::StatusComponent): it is
  # over, the visitor is registered, it is fully booked, places are left, or a registration
  # is asked for. Nil where none of this applies.
  def projekt_event_status_kind(projekt_event)
    return :past if projekt_event_ended?(projekt_event)

    if projekt_event.registration_enabled?
      statuses = own_projekt_event_registrations(projekt_event).pluck(:status)
      own = OWN_REGISTRATION_STATUSES.find { |status| statuses.include?(status) }
      return :"own_#{own}" if own
    end

    return if !projekt_event.registration_enabled? || projekt_event.started?
    return :full if projekt_event.fully_booked?

    projekt_event.attendee_limit? ? :spots : :registration
  end

  def projekt_event_ended?(projekt_event)
    (projekt_event.end_datetime || projekt_event.datetime) < Time.zone.now
  end

  # The page of an event shows the registration while one is possible, and afterwards to
  # who was registered.
  def projekt_event_registration_shown?(projekt_event)
    projekt_event.registration_enabled? &&
      (!projekt_event_ended?(projekt_event) || own_projekt_event_registrations(projekt_event).exists?)
  end

  private

    def projekt_event_weekday(time)
      l(time.to_date, format: "%a")
    end

    def projekt_event_moment_text(time)
      t("custom.content_cards.events.time.at", date: projekt_event_date_text(time),
                                               time: time.strftime("%H:%M"))
    end

    # "Do., 10. Dezember 2026": who plans a visit decides by the weekday.
    def projekt_event_date_text(time)
      l(time.to_date, format: t("custom.projekt_events.date_format"))
    end
end
