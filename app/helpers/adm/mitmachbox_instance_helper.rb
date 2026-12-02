# Formatting for the instance page /adm/mitmachbox. Everything comes from the
# platform and is read tolerantly: a missing or unreadable value shows as a
# dash. Times and dates are in Mitmachbox::TIME_ZONE. The texts are plain
# strings, so the views escape whatever the platform sent.
module Adm::MitmachboxInstanceHelper
  MITMACHBOX_MISSING = "–".freeze
  MITMACHBOX_SYNC_STATES = %w[ok late missed silent outside_window].freeze

  def mitmachbox_instance_value(value)
    value.presence || MITMACHBOX_MISSING
  end

  # 1234 as "1.234" in German: the German number format in this app's locale
  # files is the English one (as in Adm::Projekts::MitmachboxResultsHelper).
  def mitmachbox_instance_number(value)
    return MITMACHBOX_MISSING unless value.is_a?(Numeric)

    options = I18n.locale.to_s.start_with?("de") ? { delimiter: ".", separator: "," } : {}
    number_with_delimiter(value.round, options)
  end

  def mitmachbox_instance_percent(value)
    return MITMACHBOX_MISSING unless value.is_a?(Numeric)

    number_to_percentage(value.round, precision: 0)
  end

  # "dd.mm.yyyy HH:MM" from an ISO 8601 time.
  def mitmachbox_instance_time(value)
    time = Time.iso8601(value.to_s).in_time_zone(::Mitmachbox::TIME_ZONE)
    time.strftime("%d.%m.%Y %H:%M")
  rescue ArgumentError
    MITMACHBOX_MISSING
  end

  # "dd.mm.yyyy" from an ISO 8601 date or a Date.
  def mitmachbox_instance_date(value)
    date = value.is_a?(Date) ? value : Date.iso8601(value.to_s)
    date.strftime("%d.%m.%Y")
  rescue Date::Error
    MITMACHBOX_MISSING
  end

  # The share of online answers in all answers of a survey, or a dash without
  # any answer.
  def mitmachbox_instance_web_share(survey)
    total = survey["total"]
    web = survey["web_total"]
    return MITMACHBOX_MISSING unless total.is_a?(Numeric) && web.is_a?(Numeric) && total.positive?

    mitmachbox_instance_percent(web * 100.0 / total)
  end

  def mitmachbox_instance_sync_state(state)
    key = MITMACHBOX_SYNC_STATES.include?(state) ? state : "unknown"

    t("adm.mitmachbox_instance.overview.sync_states.#{key}")
  end

  # The height of a trend bar in percent of the busiest day.
  PHASE_STATES = %w[running planned inactive finished].freeze

  # Where a Mitmachbox phase stands in Consul: not activated, finished (its end
  # has passed), planned (its start is ahead) or running.
  def mitmachbox_instance_phase_state(phase)
    today = Time.zone.today
    return "inactive" unless phase.active?
    return "finished" if phase.end_date.present? && phase.end_date < today
    return "planned" if phase.start_date.present? && phase.start_date > today

    "running"
  end

  # "01.12.2026 bis 31.12.2026", "ab …", "bis …" or "ohne Zeitraum".
  def mitmachbox_instance_phase_period(phase)
    scope = "adm.mitmachbox_instance.overview.phase_period"
    from = phase.start_date&.strftime("%d.%m.%Y")
    to = phase.end_date&.strftime("%d.%m.%Y")

    if from && to then t("#{scope}.both", from: from, to: to)
    elsif from then t("#{scope}.from", from: from)
    elsif to then t("#{scope}.to", to: to)
    else t("#{scope}.none")
    end
  end

  # The last day of the next return as "dd.mm.yyyy" (see
  # mitmachbox_instance_next_return), a dash when it reads as no date.
  def mitmachbox_instance_next_return_day(next_return)
    last_day = mitmachbox_instance_to_date(next_return["last_day"]) || mitmachbox_instance_last_day(next_return["ends_at"])
    last_day ? last_day.strftime("%d.%m.%Y") : MITMACHBOX_MISSING
  end

  # { labels: ["Mo 30.11.", ...], values: [ints] }: the 14 days of the trend for
  # the bar chart, labelled like the timeline of the evaluation.
  def mitmachbox_instance_trend_chart(trend)
    weekdays = t("date.abbr_day_names")
    labels = trend.map do |day|
      date = day[:date].is_a?(Date) ? day[:date] : Date.iso8601(day[:date].to_s)
      "#{weekdays[date.wday]} #{date.strftime('%d.%m.')}"
    rescue Date::Error
      MITMACHBOX_MISSING
    end

    { labels: labels, values: trend.map { |day| day[:count].to_i } }
  end

  # The German line of an alert, built from its payload with the keys the
  # platform's AlertText reads (api/app/models/alert_text.rb, AlertScan for
  # quiet_box). An unknown kind gets the generic line.
  def mitmachbox_instance_alert_line(alert)
    payload = alert["payload"].is_a?(Hash) ? alert["payload"] : {}
    box = mitmachbox_instance_value(payload["serial"].to_s)
    scope = "adm.mitmachbox_instance.alerts"

    case alert["kind"]
    when "silent_box"
      since = mitmachbox_instance_since(payload["hours"], "#{scope}.since_hours")
      t("#{scope}.kinds.silent_box", box: box, since: since)
    when "quiet_box"
      since = mitmachbox_instance_since(payload["days"], "#{scope}.since_days")
      t("#{scope}.kinds.quiet_box", box: box, since: since)
    when "low_battery"
      percent = mitmachbox_instance_number(payload["battery_percent"])
      t("#{scope}.kinds.low_battery", box: box, percent: percent)
    when "loan_ending"
      t("#{scope}.kinds.loan_ending", box: box, date: mitmachbox_instance_date(payload["last_day"]))
    when "survey_closed"
      t("#{scope}.kinds.survey_closed", survey: mitmachbox_instance_value(payload["title"].to_s))
    else
      t("#{scope}.kinds.other", box: box)
    end
  end

  MITMACHBOX_ASSIGNMENT_STATUSES = %w[active scheduled ended].freeze
  MITMACHBOX_REQUEST_STATUSES = %w[offen bestaetigt abgelehnt].freeze
  MITMACHBOX_PRINT_ORDER_STATUSES = %w[bestellt versendet storniert].freeze
  MITMACHBOX_REQUEST_KINDS = %w[order extension].freeze
  MITMACHBOX_PACKAGES = %w[monat jahr kauf].freeze

  # A text from the platform: a string or a number as is, anything else (a
  # hash where a text is expected) as a dash.
  def mitmachbox_instance_text(value)
    return MITMACHBOX_MISSING unless value.is_a?(String) || value.is_a?(Numeric)

    value.to_s.presence || MITMACHBOX_MISSING
  end

  # The serial of the box of a loan row ("device" => { "serial" }).
  def mitmachbox_instance_serial(assignment)
    device = assignment["device"]

    mitmachbox_instance_text(device.is_a?(Hash) ? device["serial"] : nil)
  end

  # Cents as euros, "1.234,56 €" in German (see mitmachbox_instance_number).
  def mitmachbox_instance_money(cents)
    return MITMACHBOX_MISSING unless cents.is_a?(Numeric)

    options = I18n.locale.to_s.start_with?("de") ? { delimiter: ".", separator: "," } : {}
    number_to_currency(cents / 100.0, unit: "€", format: "%n %u", **options)
  end

  # "dd.mm.yyyy" from a date ("2026-12-01") or a time (read in
  # Mitmachbox::TIME_ZONE), a dash for anything else.
  def mitmachbox_instance_day(value)
    date = mitmachbox_instance_to_date(value)
    date ? date.strftime("%d.%m.%Y") : MITMACHBOX_MISSING
  end

  # The date of a date or a time string from the platform, nil when it is
  # neither.
  def mitmachbox_instance_to_date(value)
    return value.to_date if value.respond_to?(:to_date) && !value.is_a?(String)

    text = value.to_s
    return Time.iso8601(text).in_time_zone(::Mitmachbox::TIME_ZONE).to_date if text.include?("T")

    Date.iso8601(text)
  rescue ArgumentError
    nil
  end

  # The last day of a loan: it ends at the start of the day after it.
  def mitmachbox_instance_last_day(ends_at)
    Time.iso8601(ends_at.to_s).in_time_zone(::Mitmachbox::TIME_ZONE).then { |time| (time - 1.second).to_date }
  rescue ArgumentError
    nil
  end

  # "15.11.2026 bis 14.12.2026", or "ab 15.11.2026" for a loan without an end.
  def mitmachbox_instance_period(assignment)
    from = mitmachbox_instance_day(assignment["starts_at"])
    return t("adm.mitmachbox_instance.boxes.period_open", from: from) if assignment["ends_at"].blank?

    to = mitmachbox_instance_day(mitmachbox_instance_last_day(assignment["ends_at"]))
    t("adm.mitmachbox_instance.boxes.period", from: from, to: to)
  end

  # The platform offers a return label from this many days before the loan
  # ends (ReturnLabel::OFFER_DAYS).
  MITMACHBOX_RETURN_LABEL_OFFER_DAYS = 14

  # The end of a loan row as a time, nil when it has none or none that reads.
  def mitmachbox_instance_ends_at(assignment)
    value = assignment["ends_at"]
    return nil unless value.is_a?(String)

    Time.iso8601(value)
  rescue ArgumentError
    nil
  end

  # Whether the shipper form of a loan is worth offering, as the platform will
  # answer it (ReturnLabel.refusal_code, and the SPA's return_labels_available
  # && days_left <= 14): [:offer], [:later, first_day] when more than 14 days
  # are left, [:none] when it cannot work (no end, ended, labels unavailable).
  # `labels_available` is nil when the loan summary is unknown: then the
  # platform's answer decides.
  def mitmachbox_instance_return_label_offer(assignment, labels_available, now: Time.current)
    ends_at = mitmachbox_instance_ends_at(assignment)
    return [:none] if ends_at.nil? || labels_available == false || ends_at <= now

    offer_from = ends_at - (MITMACHBOX_RETURN_LABEL_OFFER_DAYS * 86_400)
    return [:offer] if offer_from <= now

    [:later, offer_from.in_time_zone(::Mitmachbox::TIME_ZONE).to_date]
  end

  # "1 Tag" / "14 Tage", a dash for anything but a number.
  def mitmachbox_instance_days(value)
    return MITMACHBOX_MISSING unless value.is_a?(Numeric)

    t("adm.mitmachbox_instance.boxes.days", count: value.round)
  end

  # "Nächste Rückgabe: Box 0042 bis 14.12.2026 (noch 14 Tage)" from the
  # loan summary's next_return; the last day, else the end of the loan.
  def mitmachbox_instance_next_return(next_return)
    last_day = mitmachbox_instance_to_date(next_return["last_day"]) || mitmachbox_instance_last_day(next_return["ends_at"])

    t("adm.mitmachbox_instance.boxes.next_return",
      box: mitmachbox_instance_text(next_return["serial"]),
      date: mitmachbox_instance_day(last_day),
      days: mitmachbox_instance_days(next_return["days_left"]))
  end

  # The German word of a platform status, the status as sent for one this
  # page does not know.
  def mitmachbox_instance_status(value, known, scope)
    return mitmachbox_instance_text(value) unless value.is_a?(String) && known.include?(value)

    t("adm.mitmachbox_instance.#{scope}.#{value}")
  end

  def mitmachbox_instance_assignment_status(value)
    mitmachbox_instance_status(value, MITMACHBOX_ASSIGNMENT_STATUSES, "boxes.assignment_statuses")
  end

  def mitmachbox_instance_request_status(value)
    mitmachbox_instance_status(value, MITMACHBOX_REQUEST_STATUSES, "boxes.request_statuses")
  end

  def mitmachbox_instance_print_order_status(value)
    mitmachbox_instance_status(value, MITMACHBOX_PRINT_ORDER_STATUSES, "print_orders.statuses")
  end

  def mitmachbox_instance_request_kind(value)
    mitmachbox_instance_status(value, MITMACHBOX_REQUEST_KINDS, "boxes.request_kinds")
  end

  # [label, value] for the package select.
  def mitmachbox_instance_package_options
    MITMACHBOX_PACKAGES.map { |package| [t("adm.mitmachbox_instance.boxes.request.packages.#{package}"), package] }
  end

  # The "Gewünscht" cell of a request: "01.12.2026 bis 31.12.2026" for an
  # order, "bis 15.01.2027" for an extension.
  def mitmachbox_instance_wanted(request)
    until_day = mitmachbox_instance_day(request["wanted_until"])
    return until_day if request["wanted_from"].blank?

    t("adm.mitmachbox_instance.boxes.period", from: mitmachbox_instance_day(request["wanted_from"]), to: until_day)
  end

  private

    def mitmachbox_instance_since(count, key)
      count.is_a?(Integer) ? t(key, count: count) : MITMACHBOX_MISSING
    end
end
