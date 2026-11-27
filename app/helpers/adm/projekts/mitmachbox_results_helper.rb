# Display of the results tab of a Mitmachbox phase: the filter selects, the
# summary's figures and the links of the timeline. The results argument is the
# platform's results hash (string keys), the filter a Mitmachbox::ResultsFilter.
# Every label from the platform (places, languages) goes out as plain text and
# is escaped when it is rendered.
module Adm::Projekts::MitmachboxResultsHelper
  I18N_SCOPE = "adm.projekts.phases.mitmachbox_results".freeze
  # Below this many answers the percentages swing a lot.
  FEW_RESPONSES = 30

  # The tab's URL with the filter's parameters; overrides are applied first
  # (and checked like URL parameters), e.g. view: "hourly", day: date.
  def mitmachbox_results_path_for(filter, overrides = {})
    mitmachbox_results_adm_projekts_phase_path(@projekt_phase, filter.merge(overrides).to_h)
  end

  # "1 Antwort" / "12 Antworten"
  def mitmachbox_answers_text(count)
    t("#{I18N_SCOPE}.answers", count: count, n: mitmachbox_number(count))
  end

  # 1234 as "1.234" in German, "1,234" in English. The German number format
  # in this app's locale files is the English one (custom/de-DE/rails.yml), so
  # German is spelled out here.
  def mitmachbox_number(value)
    number_with_delimiter(value, mitmachbox_number_options)
  end

  # 4.25 as "4,3" in German, "4.3" in English: one decimal.
  def mitmachbox_decimal(value)
    number_with_precision(value, mitmachbox_number_options.merge(precision: 1))
  end

  # [[label, value]] for the select "Antworten von": all, online, each place.
  def mitmachbox_channel_options(results)
    all = [[t("#{I18N_SCOPE}.filters.channel_all"), ""]]
    channels = Array(results["channels"]).map do |channel|
      [mitmachbox_channel_label(channel), Mitmachbox::ResultsFilter.channel_value(channel)]
    end

    all + channels
  end

  # [[label, value]] for the select "Sprache": all, then each answered language
  # with its answers; a filtered language nobody answered in comes last.
  def mitmachbox_language_options(results, filter)
    counts = Array(results["languages"]).to_h { |entry| [entry["language"], entry["count"]] }
    codes = counts.keys
    codes << filter.language if filter.language && !counts.key?(filter.language)

    all = [[t("#{I18N_SCOPE}.filters.language_all"), ""]]
    all + codes.map do |code|
      label = t("#{I18N_SCOPE}.filters.language_option",
                language: mitmachbox_language_name(code), answers: mitmachbox_answers_text(counts.fetch(code, 0)))
      [label, code]
    end
  end

  # [[label, value]] for the select "Stimmen".
  def mitmachbox_basis_options(results)
    counts = results["confirmation_counts"]

    [
      [t("#{I18N_SCOPE}.filters.basis_confirmed", n: mitmachbox_number(counts["confirmed"])), "confirmed"],
      [t("#{I18N_SCOPE}.filters.basis_all", n: mitmachbox_number(counts["all"])), "all"]
    ]
  end

  # Only worth offering when answers came from more than one place.
  def mitmachbox_show_channel_filter?(results)
    Array(results["channels"]).size > 1
  end

  # A version with languages, answers in more than one, or a language filter.
  def mitmachbox_show_language_filter?(results, filter)
    Array(results.dig("version", "languages")).any? || Array(results["languages"]).size > 1 || filter.language.present?
  end

  # Once anything is confirmed, when only confirmed votes count, or with a
  # basis filter.
  def mitmachbox_show_basis_filter?(results, filter)
    results.dig("confirmation_counts", "confirmed").to_i.positive? || results["basis"] == "confirmed" || filter.basis.present?
  end

  def mitmachbox_show_filters?(results, filter)
    mitmachbox_show_channel_filter?(results) || mitmachbox_show_language_filter?(results, filter) ||
      mitmachbox_show_basis_filter?(results, filter)
  end

  # The language by its name; the code when the name is not known.
  def mitmachbox_language_name(code)
    t("#{I18N_SCOPE}.language_names.#{code}", default: code.to_s)
  end

  # "alle über Boxen", "alle online" or "30 über Boxen · 10 online".
  def mitmachbox_channel_split(results)
    device = results.dig("responses_total_by_source", "device").to_i
    web = results.dig("responses_total_by_source", "web").to_i

    if web.zero?
      t("#{I18N_SCOPE}.summary.all_device")
    elsif device.zero?
      t("#{I18N_SCOPE}.summary.all_web")
    else
      t("#{I18N_SCOPE}.summary.split", device: mitmachbox_number(device), web: mitmachbox_number(web))
    end
  end

  # "14.11.2026 – 27.11.2026" in the box's time zone, one date when both
  # ends fall on one day, nil without answers.
  def mitmachbox_results_period(results)
    first = mitmachbox_local_date(results["first_captured_at"])
    last = mitmachbox_local_date(results["last_captured_at"])
    return nil unless first && last
    return first if first == last

    t("#{I18N_SCOPE}.summary.period", from: first, to: last)
  end

  # "Deutsch 75 % · Türkisch 25 %" over every answer of the version, or nil
  # when the version has no languages and answers came in one language only.
  def mitmachbox_language_shares(results)
    entries = Array(results["languages"])
    total = entries.sum { |entry| entry["count"] }
    return nil unless total.positive? && (Array(results.dig("version", "languages")).any? || entries.size > 1)

    entries.map do |entry|
      t("#{I18N_SCOPE}.summary.language_share",
        language: mitmachbox_language_name(entry["language"]), percent: (entry["count"] * 100.0 / total).round)
    end.join(" · ")
  end

  # What one answer weighs in percentage points.
  def mitmachbox_few_answers_points(total)
    (100.0 / total).round
  end

  # The title of the alert when the tab cannot load. A survey in no project
  # of this instance is explained here, not with the general text about
  # linking a foreign project.
  def mitmachbox_results_error_title(error)
    return t("adm.projekts.mitmachbox.errors.deployment_foreign_project") if error.api_code == "foreign_project"

    mitmachbox_error_message(error)
  end

  private

    def mitmachbox_number_options
      I18n.locale.to_s.start_with?("de") ? { delimiter: ".", separator: "," } : {}
    end

    # "Online · 10 Antworten", "Rathaus (MMB-V2-0007) · 3 Antworten",
    # "Rathaus (2 Boxen) · 5 Antworten".
    def mitmachbox_channel_label(channel)
      answers = mitmachbox_answers_text(channel["count"])
      return t("#{I18N_SCOPE}.filters.channel_web", answers: answers) if channel["source"] == "web"

      place = channel["location"].presence || t("#{I18N_SCOPE}.filters.no_place")
      devices = Array(channel["devices"])
      return t("#{I18N_SCOPE}.filters.channel_place", place: place, answers: answers) if devices.empty?

      boxes = devices.size > 1 ? t("#{I18N_SCOPE}.filters.boxes", count: devices.size) : devices.first
      t("#{I18N_SCOPE}.filters.channel_box", place: place, boxes: boxes, answers: answers)
    end

    def mitmachbox_local_date(iso)
      return nil if iso.blank?

      Time.iso8601(iso.to_s).in_time_zone(Mitmachbox.time_zone).strftime("%d.%m.%Y")
    rescue ArgumentError
      nil
    end
end
