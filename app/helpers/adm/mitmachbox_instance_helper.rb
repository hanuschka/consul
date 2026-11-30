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
  def mitmachbox_instance_bar_height(count, max)
    return 0 unless max.positive?

    (count * 100.0 / max).round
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

  private

    def mitmachbox_instance_since(count, key)
      count.is_a?(Integer) ? t(key, count: count) : MITMACHBOX_MISSING
    end
end
