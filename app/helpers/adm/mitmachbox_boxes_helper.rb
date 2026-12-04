# Display of a Mitmachbox's state on the box page and in the box tab: battery,
# firmware, deployment period, window labels and tags. The device, deployment
# and window arguments are the platform's API hashes (string keys).
module Adm::MitmachboxBoxesHelper
  LOW_BATTERY_PERCENT = 20
  LONG_BATTERY_DAYS = 180
  LONG_NORMAL_SECONDS = 43_200
  I18N_SCOPE = "adm.projekts.mitmachbox.boxes".freeze

  # "78 %", below 20 % "19 % · bitte laden" in danger style, none "–"; with a
  # forecast from the platform a second line "reicht ca. 115 Tage".
  def mitmachbox_battery_text(device, battery_days)
    safe_join([mitmachbox_battery_percent(device["battery_percent"]), mitmachbox_battery_forecast(battery_days)].compact)
  end

  # "2.1.0 · Update wartet", labelled Firmware where it is shown (the pending update is read-only).
  def mitmachbox_firmware_text(device)
    version = device["firmware_version"].presence
    text = version ? t("#{I18N_SCOPE}.firmware.version", version: version) : t("#{I18N_SCOPE}.firmware.unknown")
    update = device["firmware_update"] || {}
    # The box gave up on the update and kept its version.
    return t("#{I18N_SCOPE}.firmware.update_failed", version: text) if %w[rolled_back failed].include?(update["state"])
    return text if update["target_version"].blank?

    case update["state"]
    when "downloading" then t("#{I18N_SCOPE}.firmware.update_running", version: text)
    when "idle", "offered" then t("#{I18N_SCOPE}.firmware.update_pending", version: text)
    else text
    end
  end

  # "seit 01.11.2026 bis 30.11.2026"; "ab" while the deployment has not started;
  # "–" without a readable start.
  def mitmachbox_period_text(deployment)
    starts_at = mitmachbox_time(deployment["starts_at"])
    return "–" if starts_at.nil?

    ends_at = mitmachbox_time(deployment["ends_at"])
    prefix = starts_at > Time.current ? "from" : "since"
    key = ends_at ? "#{prefix}_until" : prefix
    t("#{I18N_SCOPE}.period.#{key}", from: mitmachbox_date(starts_at), to: ends_at && mitmachbox_date(ends_at))
  end

  # "Normal – alle 12 Std." (or "alle 2 Std." on a box with the shorter
  # normal); short: "live" / "häufig" / "normal".
  def mitmachbox_interval_label(interval, normal_seconds, short: false)
    return t("#{I18N_SCOPE}.interval.short.#{interval}") if short

    short_normal = interval == "normal" && normal_seconds < LONG_NORMAL_SECONDS
    t("#{I18N_SCOPE}.interval.#{short_normal ? 'normal_short_box' : interval}")
  end

  # A time of the platform's API; nil when missing or unreadable.
  def mitmachbox_time(iso)
    iso.present? ? Time.iso8601(iso.to_s) : nil
  rescue ArgumentError
    nil
  end

  # The badges of a window: ["vorbei"], ["≈ 1,2 MB/Monat"] or, while it runs,
  # ["läuft gerade", "≈ 1,2 MB/Monat"] (a running window costs data too, as on
  # the platform). normal_seconds is the box's normal_sync_seconds.
  def mitmachbox_window_badges(window, deployment, now, normal_seconds:)
    mb = Mitmachbox::ScheduleEstimate.window_mb(window, normal_seconds: normal_seconds, now: now)
    return [t("#{I18N_SCOPE}.window.past")] if mb.nil?

    estimate = t("#{I18N_SCOPE}.window.estimate", mb: mitmachbox_mb(mb))
    mitmachbox_window_running?(window, deployment, now) ? [t("#{I18N_SCOPE}.window.running"), estimate] : [estimate]
  end

  # Whether any window of the deployments still counts in the estimate (a
  # one-off window whose day is over does not).
  def mitmachbox_counted_windows?(deployments, now, normal_seconds:)
    deployments.flat_map { |deployment| Array(deployment["windows"]) }.any? do |window|
      !Mitmachbox::ScheduleEstimate.window_mb(window, normal_seconds: normal_seconds, now: now).nil?
    end
  end

  # A window runs only while its deployment is active and the Berlin wall
  # clock is inside it (weekday or date, then minute).
  def mitmachbox_window_running?(window, deployment, now)
    deployment["status"] == "active" && mitmachbox_window_covers?(window, now)
  end

  # The choices of a start or end select: minutes from midnight, labelled H:MM
  # ("0:15", "24:00").
  def mitmachbox_minute_options(minutes)
    minutes.map { |minute| [format("%d:%02d", minute / 60, minute % 60), minute] }
  end

  # The locations a new window can name: those of the box's deployments (of
  # every survey, as on the platform), trimmed, one per spelling ignoring case
  # (the first one wins), sorted ignoring case.
  def mitmachbox_location_suggestions(deployments)
    deployments.filter_map { |deployment| deployment["location"].to_s.strip.presence }
               .uniq(&:downcase)
               .sort_by(&:downcase)
  end

  # One decimal with the separator of the page language ("23,5" in German).
  def mitmachbox_mb(value)
    number_with_precision(value, precision: 1, separator: t("#{I18N_SCOPE}.decimal_separator"))
  end

  private

  def mitmachbox_battery_percent(percent)
    return t("#{I18N_SCOPE}.battery.none") if percent.nil?

    value = [percent, 100].min.round
    return t("#{I18N_SCOPE}.battery.percent", n: value) unless percent < LOW_BATTERY_PERCENT

    content_tag(:span, t("#{I18N_SCOPE}.battery.low", n: value), class: "kern-badge kern-badge--danger")
  end

  def mitmachbox_battery_forecast(days)
    return nil if days.nil?

    text = if days > LONG_BATTERY_DAYS then t("#{I18N_SCOPE}.battery.days_long")
           elsif days == 1 then t("#{I18N_SCOPE}.battery.days_one")
           else t("#{I18N_SCOPE}.battery.days_other", n: days)
           end
    content_tag(:div, text, class: "kern-body kern-body--small")
  end

  def mitmachbox_date(time)
    time.in_time_zone(Mitmachbox::TIME_ZONE).strftime("%d.%m.%Y")
  end

  def mitmachbox_window_covers?(window, now)
    local = now.in_time_zone(Mitmachbox::TIME_ZONE)
    minute = local.hour * 60 + local.min
    today = window["kind"] == "once" ? window["date"] == local.to_date.iso8601 : Array(window["weekdays"]).include?(local.to_date.cwday)
    today && minute >= window["starts_at_minute"] && minute < window["ends_at_minute"]
  end
end
