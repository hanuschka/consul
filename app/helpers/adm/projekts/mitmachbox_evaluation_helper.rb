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
        count: channel["count"].to_i }
    end
  end

  # [{ label:, value:, icon:, fa_icon: }] for the tiles of the first block.
  def mitmachbox_evaluation_kpis(stats)
    KPI_TILES.map do |tile|
      { label: t("#{KPI_SCOPE}.kpis.#{tile[:label]}"), value: mitmachbox_number((stats || {})[tile[:key]].to_i),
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
end
