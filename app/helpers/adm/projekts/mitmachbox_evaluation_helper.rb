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
  KPI_TILES = [
    { key: "responses_total", label: "responses", icon: "forum", fa_icon: "fa-comments" },
    { key: "responses_device", label: "device", icon: "tablet_mac", fa_icon: "fa-tablet-alt" },
    { key: "responses_web", label: "web", icon: "language", fa_icon: "fa-globe" },
    { key: "places_count", label: "places", icon: "location_on", fa_icon: "fa-map-marker-alt" },
    { key: "days_count", label: "days", icon: "calendar_today", fa_icon: "fa-calendar-day" },
    { key: "open_text_count", label: "open_texts", icon: "edit_note", fa_icon: "fa-pen" }
  ].freeze

  # { labels: ["Mo 17.11.", ...], values: [3, ...] }: the days of the results'
  # daily window. Empty when the window is missing or malformed.
  def mitmachbox_evaluation_daily(results)
    timeline = Mitmachbox::ResultsTimeline.new(results || {}, view: "daily", day: nil)

    { labels: timeline.labels, values: timeline.values.map(&:to_i) }
  rescue ArgumentError, TypeError
    { labels: [], values: [] }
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
end
