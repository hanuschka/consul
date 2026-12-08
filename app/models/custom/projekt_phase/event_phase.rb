class ProjektPhase::EventPhase < ProjektPhase
  has_many :projekt_events, foreign_key: :projekt_phase_id,
    dependent: :destroy, inverse_of: :projekt_phase

  def name
    "event_phase"
  end

  def resources_name
    "projekt_events"
  end

  def resource_count
    projekt_events.count
  end

  def customizable_email_templates
    [
      ["NotificationServiceMailer", "new_projekt_event"]
    ]
  end

  def admin_nav_bar_items
    %w[naming general_settings].push(resources_name, "email_templates")
  end

  # Admins cannot give an event phase a duration: it ends with its last event,
  # and runs open-ended again once it has no events.
  def update_end_date_from_events
    last_end = ProjektEvent.where(projekt_phase_id: id)
                           .pluck(:datetime, :end_datetime)
                           .filter_map { |starts_at, ends_at| ends_at || starts_at }
                           .max
    new_end_date = last_end&.in_time_zone&.to_date
    return if end_date == new_end_date

    update_columns(end_date: new_end_date, updated_at: Time.current)
  end

  # The date the phase tab shows: the next event while one is ahead, the last one afterwards.
  def tab_date
    next_event = projekt_events.sort_by_incoming.first
    return next_event.datetime.to_date if next_event

    projekt_events.filter_map { |event| event.end_datetime || event.datetime }.max&.to_date
  end

  def safe_to_destroy?
    projekt_events.empty?
  end

  private

    def phase_specific_permission_problems(user, location)
      return :organization if user.organization?
    end
end
