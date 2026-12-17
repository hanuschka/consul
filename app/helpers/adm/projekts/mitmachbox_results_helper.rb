# Display of the results tab of a Mitmachbox phase: the filter selects, the
# summary's figures and the links of the timeline. The results argument is the
# platform's results hash (string keys), the filter a Mitmachbox::ResultsFilter.
# Every label from the platform (places, languages) goes out as plain text and
# is escaped when it is rendered.
module Adm::Projekts::MitmachboxResultsHelper
  I18N_SCOPE = "adm.projekts.phases.mitmachbox_results".freeze
  OPEN_ANSWERS_I18N_SCOPE = "#{I18N_SCOPE}.open_answers".freeze
  SUSPICIOUS_I18N_SCOPE = "#{I18N_SCOPE}.suspicious".freeze
  # Below this many answers the percentages swing a lot.
  FEW_RESPONSES = 30
  # How far ahead of a survey's start the page already waits for it.
  LIVE_LOOKAHEAD = 60.minutes
  LIVE_START_GRACE = 1.minute

  # The tab's URL with the filter's parameters; overrides are applied first
  # (and checked like URL parameters), e.g. view: "hourly", day: date.
  def mitmachbox_results_path_for(filter, overrides = {})
    mitmachbox_results_adm_projekts_phase_path(@projekt_phase, filter.merge(overrides).to_h)
  end

  # The URL of the minute refresh: the tab with the filter, the id of the
  # published version the page shows (so the answer can tell that the survey
  # has moved on to another one) and the marker refresh=1. Only a request with
  # the marker is answered with the refresh's turbo stream; the filter, the
  # chips, the day links and the CSV links never carry it.
  def mitmachbox_refresh_url(results, filter)
    path = mitmachbox_results_path_for(filter)
    version = results.dig("version", "id")
    query = {}
    query[:version] = version.to_i if version
    query[Adm::Projekts::MitmachboxResultsActions::REFRESH_PARAM] = 1

    "#{path}#{path.include?('?') ? '&' : '?'}#{query.to_query}"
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
  # A filtered channel the platform does not list (an old link) comes last, so
  # the select shows what the figures are filtered by.
  def mitmachbox_channel_options(results, filter = nil)
    all = [[t("#{I18N_SCOPE}.filters.channel_all"), ""]]
    channels = Array(results["channels"]).map do |channel|
      [mitmachbox_channel_label(channel), Mitmachbox::ResultsFilter.channel_value(channel)]
    end

    options = all + channels
    options << mitmachbox_unlisted_channel_option(filter.channel) if filter&.channel && channels.none? { |_, value| value == filter.channel }
    options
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

  # [[label, value]] for the select "Stimmen". The blank option stands for the
  # project's own rule and sets no filter; the platform echoes the effective
  # basis in results["basis"], so that value is never used to pick an option.
  def mitmachbox_basis_options(results, filter)
    counts = results["confirmation_counts"] || {}

    [
      [mitmachbox_basis_project_label(results, filter), ""],
      [t("#{I18N_SCOPE}.filters.basis_all", n: mitmachbox_number(counts["all"])), "all"],
      [t("#{I18N_SCOPE}.filters.basis_confirmed", n: mitmachbox_number(counts["confirmed"])), "confirmed"]
    ]
  end

  # How the page keeps its figures fresh: { active: true } while the survey is
  # live (refresh every minute), { active: false, start_at: iso } when it goes
  # live within the hour (one refresh at the start), nil otherwise. A start
  # that passed less than a minute ago still counts: the platform's answer may
  # come from the 50-second cache and not know yet that the survey is live.
  def mitmachbox_live_refresh(results, now = Time.current)
    return { active: true } if results["live_now"]

    start = mitmachbox_parse_time(results["live_from"])
    return nil unless start && start > now - LIVE_START_GRACE && start <= now + LIVE_LOOKAHEAD

    { active: false, start_at: start.utc.iso8601 }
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
  # With a basis filter (so it can be reset), otherwise only when the choice
  # changes the figures: all votes and confirmed votes differ, and something
  # is confirmed or only confirmed votes count.
  def mitmachbox_show_basis_filter?(results, filter)
    return true if filter.basis.present?

    counts = results["confirmation_counts"] || {}
    return false if counts["all"].to_i == counts["confirmed"].to_i

    counts["confirmed"].to_i.positive? || results["basis"] == "confirmed"
  end

  # The first basis option, the rule set in the overview: named after the
  # basis the platform applied, which without a basis filter is that rule
  # (with one it is the filter, so the label stays unnamed).
  def mitmachbox_basis_project_label(results, filter)
    basis = results["basis"] if filter.basis.blank?
    return t("#{I18N_SCOPE}.filters.basis_project") unless %w[all confirmed].include?(basis)

    t("#{I18N_SCOPE}.filters.basis_project_#{basis}")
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

  # True when any question of the version has an open answer option: only
  # then the tab offers the free texts (a frame per question and the CSV).
  def mitmachbox_open_answers?(results)
    Array(results["questions"]).any? do |question|
      Mitmachbox::QuestionResult.new(question, responses_total: results["responses_total"]).open_option?
    end
  end

  # The frame's id and its parts (:list, :more, :notice) for one question. The
  # question's number is all that goes in, never a text.
  def mitmachbox_open_answers_dom_id(question_id, part = nil)
    ["mitmachbox-open-answers-#{question_id.to_i}", part].compact.join("-")
  end

  # The URL the lazy frame of a question loads (and, with a page, the link to
  # that page): the question and the filter's channel and language, and for a
  # page the total the list was rendered with (a count, so the next page can
  # make up for texts deleted since). Never a text.
  def mitmachbox_open_answers_frame_path(question_id, filter, page: nil, total: nil, phase: @projekt_phase)
    adm_projekts_phase_mitmachbox_open_answers_path(
      phase, **filter.to_h.slice(:channel, :language), question_id: question_id.to_i, page: page,
                      total: total&.to_i
    )
  end

  # The filter's channel and language as form parameters of a row's buttons,
  # so a hide or delete answers for the same filtered list.
  def mitmachbox_open_answers_filter_params(filter)
    filter.to_h.slice(:channel, :language)
  end

  # Turbo Stream: the one sentence in the frame's notice. nil without a
  # question (a request that does not name it), so callers can compact.
  def mitmachbox_open_answers_notice_stream(question_id, notice)
    return unless question_id.to_i.positive?

    turbo_stream.update mitmachbox_open_answers_dom_id(question_id, :notice),
      partial: "adm/projekts/mitmachbox_open_answers/notice", locals: { notice: notice }
  end

  # The frame's title: the count of every text, split into visible and hidden
  # ones when some are hidden (the evaluation counts the visible ones only).
  # hidden is nil when the platform could not say.
  def mitmachbox_open_answers_title(total, hidden)
    hidden = hidden.to_i.clamp(0, total.to_i)
    return mitmachbox_open_answers_text("title", n: mitmachbox_number(total)) if hidden.zero?

    mitmachbox_open_answers_text("title_hidden", visible: mitmachbox_number(total.to_i - hidden),
                                                 hidden: mitmachbox_number(hidden))
  end

  # Turbo Stream: the frame's title after a write; the title goes when no
  # text is left.
  def mitmachbox_open_answers_title_stream(question_id, total, hidden = nil)
    target = mitmachbox_open_answers_dom_id(question_id, :title)
    return turbo_stream.remove(target) unless total.to_i.positive?

    turbo_stream.update target, mitmachbox_open_answers_title(total, hidden)
  end

  def mitmachbox_open_answers_text(key, **options)
    t("#{OPEN_ANSWERS_I18N_SCOPE}.#{key}", **options)
  end

  # "Rathaus · 26.11.2026 10:30", "online · …", "Ohne Standort · …", with
  # " · ausgeblendet" for a hidden text. The place is a label from the
  # platform and goes out as plain text; the time is shown in the box's zone.
  def mitmachbox_open_answer_meta(item)
    place = if item["source"] == "web"
      mitmachbox_open_answers_text("place_web")
    else
      item["location"].presence || mitmachbox_open_answers_text("place_none")
    end
    time = mitmachbox_open_answer_time(item["submitted_at"]) || "–"

    mitmachbox_open_answers_text(item["hidden"] ? "meta_hidden" : "meta", place: place, time: time)
  end

  # "1 auffällige Häufung" / "3 auffällige Häufungen"
  def mitmachbox_suspicious_head(suspicious)
    count = Array(suspicious["groups"]).size
    t("#{SUSPICIOUS_I18N_SCOPE}.head", count: count, n: mitmachbox_number(count))
  end

  # "3 gleiche Durchläufe an Box MMB-V2-0007 am 24.11.2026" for a box group,
  # "4 Antworten online am 23.11.2026" for a web group. The serial comes from
  # the platform and goes out as plain text; the day is the Berlin day.
  def mitmachbox_suspicious_row(group)
    date = mitmachbox_local_date(group["first_at"]) || "–"
    count = mitmachbox_number(group["count"].to_i)

    if group["kind"] == "box"
      t("#{SUSPICIOUS_I18N_SCOPE}.row_box", n: count, serial: group["device_serial"].to_s, date: date)
    else
      t("#{SUSPICIOUS_I18N_SCOPE}.row_web", n: count, date: date)
    end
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

    def mitmachbox_unlisted_channel_option(channel)
      return [mitmachbox_channel_label("source" => "web", "count" => 0), channel] if channel == "web"

      [channel.delete_prefix("loc:").presence || t("#{I18N_SCOPE}.filters.no_place"), channel]
    end

    def mitmachbox_parse_time(iso)
      Time.iso8601(iso.to_s) if iso.present?
    rescue ArgumentError
      nil
    end

    def mitmachbox_open_answer_time(iso)
      return nil if iso.blank?

      Time.iso8601(iso.to_s).in_time_zone(Mitmachbox.time_zone).strftime("%d.%m.%Y %H:%M")
    rescue ArgumentError
      nil
    end

    def mitmachbox_local_date(iso)
      return nil if iso.blank?

      Time.iso8601(iso.to_s).in_time_zone(Mitmachbox.time_zone).strftime("%d.%m.%Y")
    rescue ArgumentError
      nil
    end
end
