# The platform's hint that a new deployment or window reaches the box only
# with its next sync, ported from web/src/components/NextSyncNote.tsx and
# nextWindowStart in web/src/lib/schedule.ts (spec 2026-11-06, 9 B). Keys 1 + 3
# held for 10 s on the box sync at once.
module Mitmachbox::NextSyncNote
  QUARTER_HOUR = 15 * 60
  MINUTES_PER_DAY = 1440

  # next_sync_by: device.next_sync_by (ISO string, nil before the first sync).
  # starts_at: when the deployment or window starts (Time).
  # A next_sync_by in the past (box overdue) names no time, and only for a
  # start within one normal interval from now; a later one the box reaches
  # with a sync before it once it is back. The time is Berlin time, rounded up
  # to the quarter hour. Returns nil when no note is needed.
  def self.text(next_sync_by:, normal_seconds:, starts_at:, now:)
    return nil if next_sync_by.blank?

    by = Time.iso8601(next_sync_by)
    if by <= now
      return nil if starts_at >= now + normal_seconds

      return I18n.t("adm.projekts.mitmachbox.boxes.next_sync.overdue")
    end
    return nil if starts_at >= by

    # Exact to the fraction of a second: 14:15:00.2 rounds up to 14:30.
    rounded = Time.zone.at((by.to_r / QUARTER_HOUR).ceil * QUARTER_HOUR).in_time_zone(Mitmachbox::TIME_ZONE)
    I18n.t("adm.projekts.mitmachbox.boxes.next_sync.upcoming",
           date: I18n.l(rounded, format: I18n.t("adm.projekts.mitmachbox.boxes.next_sync.date_format")),
           time: I18n.l(rounded, format: I18n.t("adm.projekts.mitmachbox.boxes.next_sync.time_format")))
  end

  # When a window plays for the first time: a one-off window on its date, a
  # weekly one on the first of the next 8 days (today included) with its
  # weekday that has not ended yet; one running now plays now.
  def self.next_window_start(window, now:)
    return once_start(window) if window["kind"] == "once"

    local = now.in_time_zone(Mitmachbox::TIME_ZONE)
    minute = local.hour * 60 + local.min
    8.times do |offset|
      day = local.to_date + offset
      next unless Array(window["weekdays"]).include?(day.cwday)
      next if offset.zero? && minute >= window["ends_at_minute"]
      return moment(day, minute) if offset.zero? && minute >= window["starts_at_minute"]

      return moment(day, window["starts_at_minute"])
    end
    nil
  end

  def self.once_start(window)
    window["date"] ? moment(Date.iso8601(window["date"]), window["starts_at_minute"]) : nil
  end

  # The instant of a Berlin wall-clock time (1440 = next midnight).
  def self.moment(date, minute)
    days, rest = minute.divmod(MINUTES_PER_DAY)
    day = date + days
    Mitmachbox.time_zone.local(day.year, day.month, day.day, rest / 60, rest % 60)
  end

  private_class_method :once_start, :moment
end
