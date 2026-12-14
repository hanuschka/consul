# Display of the stored statistics of a Mitmachbox phase in the project
# evaluation (see Mitmachbox::EvaluationStats for the shape). The arguments are
# the stored or live "results" and "report" hashes, string keys, read
# tolerantly: a missing key is an empty value. Every label from the platform
# (places, languages, prompts) goes out as plain text and is escaped when it is
# rendered. Free texts are not part of the stored data and never appear here.
module Adm::Projekts::MitmachboxEvaluationHelper
  include Adm::Projekts::MitmachboxResultsHelper

  KPI_SCOPE = "adm.projekts.projekts.evaluation.mitmachbox".freeze
  HOURS = Mitmachbox::ResultsTimeline::HOURS
  WORDCLOUD_SIZES = 5
  # Without the platform's flag, a cloud of fewer texts than this counts as too few.
  WORDCLOUD_MIN_TEXTS = 20
  CROSSTAB_SCOPE = "#{KPI_SCOPE}.crosstabs".freeze
  ROUNDS_SCOPE = "#{KPI_SCOPE}.rounds".freeze
  CROSSTAB_CHANNEL = "channel".freeze
  CROSSTAB_CHOICE_TYPES = %w[single_choice multiple_choice].freeze
  # The platform's rule: a group of fewer answers is a tendency, never a finding.
  CROSSTAB_SMALL_GROUP = 10
  KPI_TILES = [
    { key: "responses_total", label: "responses", icon: "forum", fa_icon: "fa-comments" },
    { key: "responses_device", label: "device", icon: "tablet_mac", fa_icon: "fa-tablet-alt" },
    { key: "responses_web", label: "web", icon: "language", fa_icon: "fa-globe" },
    { key: "places_count", label: "places", icon: "location_on", fa_icon: "fa-map-marker-alt" },
    { key: "days_count", label: "days", icon: "calendar_today", fa_icon: "fa-calendar-day" },
    { key: "open_text_count", label: "open_texts", icon: "edit_note", fa_icon: "fa-pen" }
  ].freeze

  # { labels: ["Mo 17.11.", ...], values: [3, ...] }: the answers per day over
  # the whole run (first to last day with answers, gap days 0), see
  # Mitmachbox::RunDays. The labels have the format of the daily view of the
  # results tab. Empty when there is no hourly data.
  # The question box's copy: a Mitmachbox phase asks about its survey's
  # answers, the other phases about their proposals.
  def ai_question_copy(key, projekt_phase)
    scope = "custom.participation_stats.ai_question"
    return t("#{scope}.#{key}") unless projekt_phase.is_a?(ProjektPhase::MitmachboxPhase)

    t("#{scope}.mitmachbox.#{key}")
  end

  def mitmachbox_evaluation_daily(results)
    run = Mitmachbox::RunDays.call(results)
    weekdays = t("date.abbr_day_names")

    { labels: run[:dates].map { |date| "#{weekdays[date.wday]} #{date.strftime('%d.%m.')}" },
      values: run[:counts] }
  end

  # { labels: ["0 Uhr" ... "23 Uhr"], device: [24 ints], web: [24 ints] }: the
  # answers per hour of the day, summed over the places of each source.
  def mitmachbox_evaluation_hours(report)
    hours = { labels: (0...HOURS).map { |hour| t("#{Mitmachbox::ResultsTimeline::SCOPE}.hour_label", hour: hour) },
              device: Array.new(HOURS, 0), web: Array.new(HOURS, 0) }

    Array((report || {}).dig("hourly", "channels")).each do |channel|
      source = channel["source"].to_s
      next unless %w[device web].include?(source)

      target = hours[source.to_sym]

      Array(channel["counts"]).first(HOURS).each_with_index { |count, hour| target[hour] += count.to_i }
    end

    hours
  end

  # [{ label: "Rathaus · 3 Antworten", count: 3 }], most answers first. The
  # label is the place only ("Online", the place's name, "Ohne Standort"): the
  # stored data does not know the devices.
  def mitmachbox_evaluation_channels(results)
    channels = Array((results || {})["channels"]).select { |channel| channel["count"].to_i.positive? }

    channels.each_with_index.sort_by { |channel, index| [-channel["count"].to_i, index] }.map do |channel, _index|
      { label: mitmachbox_channel_label(channel.except("devices").merge("count" => channel["count"].to_i)),
        count: channel["count"].to_i, source: channel["source"] }
    end
  end

  # [{ label:, value:, icon:, fa_icon: }] for the tiles of the first block.
  def mitmachbox_evaluation_kpis(stats)
    KPI_TILES.map do |tile|
      count = (stats || {})[tile[:key]].to_i

      { label: t("#{KPI_SCOPE}.kpis.#{tile[:label]}", count: count), value: mitmachbox_number(count),
        icon: tile[:icon], fa_icon: tile[:fa_icon] }
    end
  end

  # :unlinked, :unpublished, :no_answers or nil when there is something to show.
  def mitmachbox_evaluation_empty_state(stats)
    stats ||= {}

    return :unlinked unless stats["linked"] == true
    return :unpublished if stats["published"] == false
    return :no_answers unless stats["responses_total"].to_i.positive?

    nil
  end

  # A question of the stored results with every figure the question card
  # reads filled in, so a missing key does not take the page down.
  def mitmachbox_evaluation_question(question)
    options = Array(question["options"]).select { |option| option.is_a?(Hash) }.map do |option|
      by_source = option["count_by_source"].is_a?(Hash) ? option["count_by_source"] : {}

      option.merge("count" => option["count"].to_i, "position" => option["position"].to_i,
                   "count_by_source" => { "device" => by_source["device"].to_i, "web" => by_source["web"].to_i })
    end

    question.merge("answered" => question["answered"].to_i, "reached" => question["reached"].to_i, "options" => options)
  end

  # The shares of the languages as a list of "Deutsch 75 %"; empty when the
  # survey was answered in one language only.
  def mitmachbox_evaluation_language_shares(results)
    results ||= {}
    languages = Array(results["languages"]).map { |entry| entry.merge("count" => entry["count"].to_i) }

    mitmachbox_language_shares(results.merge("languages" => languages)).to_s.split(" · ")
  end

  # The size step 1..5 of a word of the cloud: 1 for the rarest count, 5 for
  # the most frequent one, linear in between.
  def mitmachbox_wordcloud_size(count, max)
    step = ((count.to_i - 1) * (WORDCLOUD_SIZES - 1).to_f / [max.to_i - 1, 1].max).round

    1 + step.clamp(0, WORDCLOUD_SIZES - 1)
  end

  # [{ id:, prompt:, count:, wordcloud: }] for each question with free texts.
  # The wordcloud is { words: [{ word:, size: }], hint: nil | :too_few |
  # :german_only }: the platform's aggregated words in its order, never a text.
  def mitmachbox_evaluation_open_responses(results, report)
    clouds = Array((report || {})["open_answer_wordclouds"]).select { |entry| entry.is_a?(Hash) }.to_h do |entry|
      [entry["question_id"], entry["wordcloud"].is_a?(Hash) ? entry["wordcloud"] : {}]
    end

    Array((results || {})["questions"]).select { |question| question.is_a?(Hash) }.filter_map do |question|
      count = question["open_answer_count"].to_i
      next unless count.positive?

      { id: question["id"], prompt: question["prompt"], count: count,
        wordcloud: mitmachbox_evaluation_wordcloud(clouds[question["id"]] || {}, count) }
    end
  end

  # The words with their size step and the hint. The hint is the platform's
  # flag (too_few, german_only); without a flag, fewer than WORDCLOUD_MIN_TEXTS
  # texts and no words count as too few.
  def mitmachbox_evaluation_wordcloud(cloud, count)
    entries = Array(cloud["words"]).select { |entry| entry.is_a?(Hash) && entry["word"].to_s.strip.present? }
    max = entries.map { |entry| entry["count"].to_i }.max.to_i
    words = entries.map do |entry|
      { word: entry["word"].to_s, size: mitmachbox_wordcloud_size([entry["count"].to_i, 1].max, max) }
    end
    too_few = cloud.key?("too_few") ? cloud["too_few"] == true : count < WORDCLOUD_MIN_TEXTS

    hint = if words.empty? && too_few
      :too_few
    elsif words.any? && cloud["german_only"] == true
      :german_only
    end

    { words: words, hint: hint }
  end

  # [{ prompt:, key:, demographic: }] for the choice questions of the version:
  # the results carry the prompt and the type, the report the lineage key (the
  # name the platform's cross tabs know a question by) and the demographic flag.
  def mitmachbox_crosstab_choice_questions(report, results)
    meta = Array((report || {})["questions"]).select { |entry| entry.is_a?(Hash) }.index_by { |entry| entry["id"] }

    Array((results || {})["questions"]).select { |question| question.is_a?(Hash) }.filter_map do |question|
      entry = meta[question["id"]]
      next unless entry && entry["lineage_key"].present? && CROSSTAB_CHOICE_TYPES.include?(question["question_type"])

      { prompt: question["prompt"].to_s, key: entry["lineage_key"].to_s, demographic: entry["demographic"] == true }
    end
  end

  # [[prompt, lineage_key]] of the questions a cross tab can be made of.
  def mitmachbox_crosstab_question_options(report, results)
    mitmachbox_crosstab_choice_questions(report, results).map { |question| [question[:prompt], question[:key]] }
  end

  # [[label, value]] of the features a question can be split by: the place of
  # the box first, then the choice questions, the demographic ones before the
  # rest, each labelled by its prompt.
  def mitmachbox_crosstab_by_options(report, results)
    questions = mitmachbox_crosstab_choice_questions(report, results)
    ordered = questions.select { |question| question[:demographic] } + questions.reject { |question| question[:demographic] }

    [[t("#{CROSSTAB_SCOPE}.channel"), CROSSTAB_CHANNEL]] + ordered.map { |question| [question[:prompt], question[:key]] }
  end

  # Whether the admin page offers the picker: there is something to evaluate
  # and a question to start from.
  def mitmachbox_crosstab_picker?(stats)
    return false unless mitmachbox_evaluation_empty_state(stats).nil?

    mitmachbox_crosstab_question_options((stats || {})["report"], (stats || {})["results"]).any?
  end

  # [{ question:, by: }] of the tables shown now. A pinned pair the platform
  # dropped (its question is gone in the current version) has no table and is
  # not in the list: the platform refuses a list with such a pair.
  def mitmachbox_crosstab_pairs(report)
    Array((report || {})["crosstabs"]).select { |table| table.is_a?(Hash) }.filter_map do |table|
      next if table["question"].blank? || table["by"].blank?

      { question: table["question"].to_s, by: table["by"].to_s }
    end
  end

  # The id of the preview frame of a phase: one per phase, so several phases
  # on one page keep their previews apart.
  def mitmachbox_crosstab_frame_id(phase_id)
    "mitmachbox-crosstab-preview-#{phase_id.to_i}"
  end

  # One table for display: { title:, headers: [option labels], rows: [{ label:,
  # n:, small:, cells: [percent] }], highlight: sentence or nil }. Read
  # tolerantly: a missing key is an empty value. Every text is the platform's
  # and is escaped when rendered.
  def mitmachbox_evaluation_crosstab(table)
    table = {} unless table.is_a?(Hash)
    options = Array(table["options"]).select { |option| option.is_a?(Hash) }
    feature = table["by"].to_s == CROSSTAB_CHANNEL ? t("#{CROSSTAB_SCOPE}.channel") : table["by_label"].to_s

    {
      title: t("#{CROSSTAB_SCOPE}.title", question: table["question_prompt"].to_s, feature: feature),
      headers: options.map { |option| option["label"].to_s },
      rows: Array(table["rows"]).select { |row| row.is_a?(Hash) }.map { |row| mitmachbox_crosstab_row(row, options.size) },
      highlight: mitmachbox_crosstab_highlight(table["highlight"])
    }
  end

  # The row of a group: its base n and the share of each option among them. A
  # group below CROSSTAB_SMALL_GROUP answers is only a tendency.
  def mitmachbox_crosstab_row(row, option_count)
    n = row["n"].to_i
    counts = Array(row["counts"])
    cells = (0...option_count).map { |index| n.positive? ? (counts[index].to_i * 100.0 / n).round : 0 }

    { label: row["label"].to_s, n: n, small: n < CROSSTAB_SMALL_GROUP, cells: cells }
  end

  # "Größter Unterschied: Gut, Online 80 % gegenüber Rathaus 40 %"; nil when
  # the platform names no difference (fewer than two groups of 10 answers).
  def mitmachbox_crosstab_highlight(highlight)
    return unless highlight.is_a?(Hash) && highlight["high"].is_a?(Hash) && highlight["low"].is_a?(Hash)

    high = highlight["high"]
    low = highlight["low"]

    t("#{CROSSTAB_SCOPE}.highlight", option: highlight["option_label"].to_s,
      group_a: high["label"].to_s, percent_a: high["percent"].to_i,
      group_b: low["label"].to_s, percent_b: low["percent"].to_i)
  end

  # The comparison of the rounds of a series for display, from the stored
  # "comparison" hash (see Mitmachbox::EvaluationStats), or nil when there is
  # none: { legend: [{ text:, current: }], questions: [{ prompt:, multiple:,
  # meta: ["Runde 1: n = 30", ...], options: [{ label:, bars: [{ round:, stat:,
  # width:, delta:, current:, small: }] }] }], not_compared: sentence or nil,
  # small_foot: true when a round is only a tendency, hints: [text], note: text
  # or nil }. A bar's width is its percent capped at 0..100. Read tolerantly:
  # unknown keys are ignored, a missing key is an empty value. Every text is
  # the platform's and is escaped when it is rendered.
  def mitmachbox_evaluation_rounds(comparison)
    return unless comparison.is_a?(Hash)

    rounds = mitmachbox_rounds_hashes(comparison["rounds"])
    numbers = rounds.to_h { |round| [round["survey_id"].to_s, mitmachbox_rounds_integer(round["round_number"])] }
    questions = mitmachbox_rounds_hashes(comparison["questions"])

    {
      legend: rounds.each_with_index.map { |round, index| mitmachbox_rounds_legend(round, current: index == rounds.size - 1) },
      questions: questions.map { |question| mitmachbox_rounds_question(question, numbers) },
      not_compared: mitmachbox_rounds_not_compared(comparison["not_compared"]),
      small_foot: questions.any? { |question| mitmachbox_rounds_entries(question, numbers).any? { |entry| entry["small"] == true } },
      hints: mitmachbox_rounds_hashes(comparison["hints"]).map { |hint| hint["text"].to_s.strip }.reject(&:blank?),
      note: comparison["representative_note"].to_s.strip.presence
    }
  end

  # The stored themes of the free texts (key open_answer_themes of the phase
  # data, see ProjektEvaluations::GeneratePhaseEvaluation) for display, or nil
  # when there is nothing to show (no tone and no question entry): { tone: String or nil, questions: [{ prompt:,
  # analysed:, total:, too_few: true when the question was left out, themes:
  # [{ title:, summary:, count:, unverified: }] }] }. Read tolerantly (string or
  # symbol keys, a missing key is an empty value). Title, summary and prompt are
  # model or platform wording and are escaped when rendered; no text id and no
  # question id is passed on.
  def mitmachbox_evaluation_open_answer_themes(stored)
    return unless stored.is_a?(Hash)

    stored = stored.with_indifferent_access
    questions = mitmachbox_themes_hashes(stored[:questions]).map { |question| mitmachbox_themes_question(question) }
    tone = stored[:tone].to_s.strip.presence
    return if tone.nil? && questions.empty?

    { tone: tone, questions: questions }
  end

  private

    def mitmachbox_themes_hashes(value)
      return [] if !value.is_a?(Array)

      value.select { |entry| entry.is_a?(Hash) }.map(&:with_indifferent_access)
    end

    def mitmachbox_themes_question(question)
      {
        prompt: question[:prompt].to_s,
        analysed: question[:analysed].to_i,
        total: question[:total].to_i,
        too_few: question[:skipped].to_s == "too_few",
        themes: mitmachbox_themes_hashes(question[:themes]).map do |theme|
          { title: theme[:title].to_s, summary: theme[:summary].to_s.strip, count: theme[:count].to_i,
            unverified: theme[:unverified] == true }
        end
      }
    end

    def mitmachbox_rounds_hashes(value)
      Array(value).select { |entry| entry.is_a?(Hash) }
    end

    # A whole number from a platform value: Numeric and String are read, anything
    # else (an Array or Hash from a faulty platform) counts as 0.
    def mitmachbox_rounds_integer(value)
      value.is_a?(Numeric) || value.is_a?(String) ? value.to_i : 0
    end

    # "Runde 2 · 01.11.2026 – 14.11.2026 · 40 Antworten · läuft noch"
    def mitmachbox_rounds_legend(round, current:)
      scope = ROUNDS_SCOPE
      period = mitmachbox_rounds_period(round["period"])
      responses = mitmachbox_rounds_integer(round["responses_total"])
      args = { n: mitmachbox_rounds_integer(round["round_number"]),
               responses: t("#{scope}.responses", count: responses, number: mitmachbox_number(responses)) }
      text = period ? t("#{scope}.legend", **args, period: period) : t("#{scope}.legend_without_period", **args)
      text += t("#{scope}.running") if round["running"] == true

      { text: text, current: current }
    end

    # "01.10.2026 – 14.10.2026", one date when only one end is known, nil when
    # none is: the period of a round is [from, to] as ISO dates.
    def mitmachbox_rounds_period(period)
      dates = (period.is_a?(Array) ? period.first(2) : []).filter_map { |value| mitmachbox_rounds_date(value) }

      dates.join(" – ").presence
    end

    def mitmachbox_rounds_date(value)
      return unless value.is_a?(String)

      Date.iso8601(value).strftime("%d.%m.%Y")
    rescue ArgumentError
      nil
    end

    # The rounds of a question the comparison lists, in its order (this round
    # last).
    def mitmachbox_rounds_entries(question, numbers)
      mitmachbox_rounds_hashes(question["rounds"]).select { |entry| numbers.key?(entry["survey_id"].to_s) }
    end

    def mitmachbox_rounds_question(question, numbers)
      entries = mitmachbox_rounds_entries(question, numbers)
      current = entries.last

      {
        prompt: question["prompt"].to_s,
        multiple: question["question_type"] == "multiple_choice",
        meta: entries.map { |entry| mitmachbox_rounds_meta(entry, numbers) },
        options: mitmachbox_rounds_hashes(current && current["options"]).each_with_index.map do |option, index|
          { label: option["label"].to_s, bars: mitmachbox_rounds_bars(option, index, entries, numbers) }
        end
      }
    end

    # "Runde 2: n = 40 · Ø 3,4 · nur Tendenz"
    def mitmachbox_rounds_meta(entry, numbers)
      text = t("#{ROUNDS_SCOPE}.meta", n: numbers[entry["survey_id"].to_s], answered: mitmachbox_number(mitmachbox_rounds_integer(entry["answered"])))
      text += t("#{ROUNDS_SCOPE}.mean", mean: mitmachbox_decimal(entry["mean"])) if entry["mean"].is_a?(Numeric)
      text += t("#{ROUNDS_SCOPE}.small") if entry["small"] == true

      text
    end

    # One bar per round for an option of the current round, matched by the
    # lineage key (by position when the platform sent none).
    def mitmachbox_rounds_bars(option, index, entries, numbers)
      entries.filter_map do |entry|
        options = mitmachbox_rounds_hashes(entry["options"])
        match = options.find { |candidate| option["lineage_key"].present? && candidate["lineage_key"] == option["lineage_key"] }
        match ||= options[index] if option["lineage_key"].blank?
        next unless match

        percent = match["percent"]

        { round: t("#{ROUNDS_SCOPE}.round", n: numbers[entry["survey_id"].to_s]),
          stat: percent.is_a?(Numeric) ? "#{mitmachbox_number(percent.round)} %" : t("#{ROUNDS_SCOPE}.no_percent"),
          width: percent.is_a?(Numeric) ? percent.round.clamp(0, 100) : 0,
          delta: mitmachbox_rounds_delta(match["delta_pp"]),
          current: entry.equal?(entries.last), small: entry["small"] == true }
      end
    end

    # "+13 Pp", "−4 Pp" (minus sign), "±0 Pp"; nil without a delta.
    def mitmachbox_rounds_delta(delta)
      return unless delta.is_a?(Numeric)

      rounded = delta.round
      sign = if rounded.positive?
        "+"
      elsif rounded.negative?
        "−"
      else
        "±"
      end

      t("#{ROUNDS_SCOPE}.delta", sign: sign, n: mitmachbox_number(rounded.abs))
    end

    def mitmachbox_rounds_not_compared(count)
      count = mitmachbox_rounds_integer(count)

      t("#{ROUNDS_SCOPE}.not_compared", count: count, n: mitmachbox_number(count)) if count.positive?
    end
end
