# Rough mobile data volume of a box's schedule, ported from the platform's
# web/src/lib/schedule.ts (Spec 12a.1). Over WLAN nothing counts, so the
# figure is the worst case. Works on the platform's API hashes (string keys).
#
# The plan looks 30 days ahead (Berlin dates, today included). On each day a
# deployment counts only if its period covers the day, and of it only the
# windows that play that day. Every day also carries the baseline: the
# `normal` syncs in the minutes outside that day's windows. The budget is per
# calendar month, so the days are grouped by month, each part is scaled up to
# its full month and the larger month is the result.
module Mitmachbox::ScheduleEstimate
  KB_PER_SYNC = 6
  BUDGET_MB = 4
  HORIZON_DAYS = 30
  WEEKS_PER_MONTH = 365.25 / 12 / 7
  MINUTES_PER_DAY = 1440

  # Interval seconds; normal is the box's normal_sync_seconds.
  def self.interval_seconds(normal_seconds)
    { "live" => 60, "haeufig" => 900, "normal" => normal_seconds }
  end

  # MB per month one window costs: interval x duration x weekdays, 6 KB per
  # sync. nil for a one-off window whose day is over.
  def self.window_mb(window, normal_seconds:, now: Time.current)
    return nil if past_once?(window, now)

    minutes = window["ends_at_minute"] - window["starts_at_minute"]
    syncs_per_day = (minutes * 60.0) / interval_seconds(normal_seconds).fetch(window["interval"])
    days_per_month = window["kind"] == "once" ? 1 : Array(window["weekdays"]).size * WEEKS_PER_MONTH
    syncs_per_day * days_per_month * KB_PER_SYNC / 1000.0
  end

  # { total_mb:, baseline_mb:, over_budget: } of the plan for the next 30 days.
  def self.plan(deployments:, normal_seconds:, now:)
    seconds = interval_seconds(normal_seconds)
    periods = deployments.map { |deployment| period_of(deployment) }
    today = now.in_time_zone(Mitmachbox::TIME_ZONE).to_date
    months = Hash.new { |hash, key| hash[key] = { windows_kb: 0.0, baseline_kb: 0.0, days: 0 } }

    HORIZON_DAYS.times do |offset|
      day = today + offset
      windows_kb, window_minutes = windows_of_day(periods, day, seconds)
      month = months[[day.year, day.month]]
      month[:windows_kb] += windows_kb
      month[:baseline_kb] += ([MINUTES_PER_DAY - window_minutes, 0].max * 60.0 / seconds["normal"]) * KB_PER_SYNC
      month[:days] += 1
    end

    best = best_month(months)
    { total_mb: best[:total_mb], baseline_mb: best[:baseline_mb], over_budget: best[:total_mb] > BUDGET_MB }
  end

  def self.past_once?(window, now)
    return false unless window["kind"] == "once" && window["date"]

    Date.iso8601(window["date"]) < now.in_time_zone(Mitmachbox::TIME_ZONE).to_date
  end

  def self.period_of(deployment)
    {
      from: berlin_date(deployment["starts_at"]),
      to: berlin_date(deployment["ends_at"]),
      windows: deployment["windows"] || []
    }
  end

  def self.berlin_date(iso)
    iso.present? ? Time.iso8601(iso).in_time_zone(Mitmachbox::TIME_ZONE).to_date : nil
  end

  # [KB of the windows playing on the day, their total minutes]
  def self.windows_of_day(periods, day, seconds)
    kb = 0.0
    minutes = 0
    periods.each do |period|
      next if (period[:from] && day < period[:from]) || (period[:to] && day > period[:to])

      period[:windows].each do |window|
        next unless plays_on?(window, day)

        length = window["ends_at_minute"] - window["starts_at_minute"]
        minutes += length
        kb += (length * 60.0 / seconds.fetch(window["interval"])) * KB_PER_SYNC
      end
    end
    [kb, minutes]
  end

  def self.plays_on?(window, day)
    if window["kind"] == "once"
      window["date"] == day.iso8601
    else
      Array(window["weekdays"]).include?(day.cwday)
    end
  end

  def self.best_month(months)
    best = { baseline_mb: 0.0, total_mb: 0.0 }
    months.each do |(year, month), part|
      scale = Date.new(year, month, -1).day.to_f / part[:days]
      baseline_mb = part[:baseline_kb] * scale / 1000.0
      total = baseline_mb + (part[:windows_kb] * scale / 1000.0)
      best = { baseline_mb: baseline_mb, total_mb: total } if total > best[:total_mb]
    end
    best
  end

  private_class_method :past_once?, :period_of, :berlin_date, :windows_of_day, :plays_on?, :best_month
end
