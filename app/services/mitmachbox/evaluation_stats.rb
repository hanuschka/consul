# The stored statistics of a Mitmachbox phase for the project evaluation, built
# from the platform's results and report of the phase's survey.
#
# The copy is whitelisted key by key and never takes a whole API hash: free
# texts are citizen input and must not reach ProjektPhaseEvaluation.data, so
# whatever the platform sends beyond the keys named here (open answers,
# themes, insights, runs, project) is dropped. Only the counts per question,
# the aggregated word clouds and the comparison of the rounds (counts and
# percentages per question and option, no free text) are kept.
#
# Reading is tolerant: unknown keys are ignored and missing keys become empty
# values. A 404 (no published version) is an empty state, every other error is
# raised, so a full generation fails and a background refresh keeps the old
# data.
class Mitmachbox::EvaluationStats
  VERSION_KEYS = %w[id version_number published_at].freeze
  QUESTION_KEYS = %w[id position prompt question_type required answered reached open_answer_count].freeze
  OPTION_KEYS = %w[id position label open_answer count count_by_source].freeze
  CROSSTAB_KEYS = %w[question by question_id question_prompt multiple_choice by_label].freeze
  CROSSTAB_ROW_KEYS = %w[key label n counts].freeze
  HIGHLIGHT_KEYS = %w[option_id option_label].freeze
  HIGHLIGHT_ROW_KEYS = %w[key label count n percent].freeze
  REPORT_QUESTION_KEYS = %w[id lineage_key demographic].freeze
  WORDCLOUD_KEYS = %w[text_count german_only too_few].freeze
  COMPARISON_ROUND_KEYS = %w[survey_id round_number title period days running responses_total].freeze
  COMPARISON_QUESTION_KEYS = %w[lineage_key prompt question_type].freeze
  COMPARISON_QUESTION_ROUND_KEYS = %w[survey_id answered small mean].freeze
  COMPARISON_OPTION_KEYS = %w[lineage_key label count percent delta_pp].freeze
  COMPARISON_HINT_KEYS = %w[kind text].freeze
  # The kept comparison fields that are texts; every other kept field is an id,
  # a number or a flag.
  COMPARISON_TEXT_KEYS = %w[title prompt label text lineage_key kind question_type].freeze

  def self.call(phase)
    new(phase).call
  end

  def initialize(phase)
    @phase = phase
  end

  def call
    return { linked: false, responses_total: 0 } unless Mitmachbox.configured? && @phase.remote_survey_created?

    survey_id = @phase.mitmachbox_survey_id
    client = Mitmachbox::Client.new
    results = as_hash(client.results.find(survey_id))
    report = as_hash(client.reports.find(survey_id))

    return unpublished if results["version"].blank?

    build(survey_id, results, report).deep_symbolize_keys
  rescue Mitmachbox::NotFoundError
    unpublished
  end

  private

    def unpublished
      { linked: true, published: false, responses_total: 0 }
    end

    def build(survey_id, results, report)
      by_source = as_hash(results["responses_total_by_source"])
      questions = results_questions(results)

      {
        linked: true,
        published: true,
        survey_id: survey_id,
        responses_total: results["responses_total"].to_i,
        responses_device: by_source["device"].to_i,
        responses_web: by_source["web"].to_i,
        places_count: places_count(results),
        days_count: days_count(results),
        languages_count: as_hashes(results["languages"]).count { |entry| entry["count"].to_i.positive? },
        open_text_count: questions.sum { |question| question["open_answer_count"] },
        results: results_copy(results, by_source, questions),
        report: report_copy(report)
      }
    end

    def results_copy(results, by_source, questions)
      version = as_hash(results["version"])
      daily = as_hash(results["daily"])

      {
        version: slice(version, VERSION_KEYS).merge("languages" => version_languages(version)),
        responses_total: results["responses_total"].to_i,
        responses_total_by_source: { "device" => by_source["device"].to_i, "web" => by_source["web"].to_i },
        first_captured_at: string_or_nil(results["first_captured_at"]),
        last_captured_at: string_or_nil(results["last_captured_at"]),
        daily: slice(daily, %w[from to]).merge("counts" => Array(daily["counts"]).map(&:to_i)),
        hourly: as_hashes(results["hourly"]).map { |entry| slice(entry, %w[hour count]) },
        channels: as_hashes(results["channels"]).map { |entry| slice(entry, %w[source location count]) },
        languages: as_hashes(results["languages"]).map { |entry| slice(entry, %w[language count]) },
        questions: questions
      }
    end

    def results_questions(results)
      as_hashes(results["questions"]).map do |question|
        slice(question, QUESTION_KEYS)
          .merge("open_answer_count" => question["open_answer_count"].to_i)
          .merge("options" => as_hashes(question["options"]).map { |option| option_copy(option) })
      end
    end

    def option_copy(option)
      by_source = as_hash(option["count_by_source"])

      slice(option, OPTION_KEYS).merge(
        "count_by_source" => { "device" => by_source["device"].to_i, "web" => by_source["web"].to_i }
      )
    end

    def report_copy(report)
      settings = as_hash(report["settings"])
      hourly = as_hash(report["hourly"])

      {
        hourly: {
          time_zone: hourly["time_zone"],
          channels: as_hashes(hourly["channels"]).map { |entry| slice(entry, %w[source location counts]) }
        },
        crosstabs: as_hashes(report["crosstabs"]).map { |table| crosstab_copy(table) },
        crosstabs_removed: report["crosstabs_removed"].to_i,
        pinned_crosstabs: as_hashes(settings["pinned_crosstabs"]).map { |pair| slice(pair, %w[question by]) },
        max_pinned: settings["max_pinned"].to_i,
        questions: as_hashes(report["questions"]).map { |question| slice(question, REPORT_QUESTION_KEYS) },
        open_answer_wordclouds: as_hashes(report["open_answer_wordclouds"]).map { |entry| wordcloud_copy(entry) },
        comparison: comparison_copy(report["comparison"])
      }
    end

    # The comparison of the rounds of a series. nil outside a series and
    # before the first publish of a later round (the platform sends null), so
    # the block stays hidden. The period is [from, to] as ISO dates, either end
    # may be nil.
    def comparison_copy(comparison)
      return nil unless comparison.is_a?(Hash)

      {
        rounds: as_hashes(comparison["rounds"]).map do |round|
          comparison_slice(round, COMPARISON_ROUND_KEYS).merge("period" => comparison_period(round["period"]))
        end,
        questions: as_hashes(comparison["questions"]).map { |question| comparison_question_copy(question) },
        not_compared: integer_or_zero(comparison["not_compared"]),
        hints: as_hashes(comparison["hints"]).map { |hint| comparison_slice(hint, COMPARISON_HINT_KEYS) },
        representative_note: string_or_nil(comparison["representative_note"])
      }
    end

    def comparison_question_copy(question)
      comparison_slice(question, COMPARISON_QUESTION_KEYS).merge(
        "rounds" => as_hashes(question["rounds"]).map do |round|
          comparison_slice(round, COMPARISON_QUESTION_ROUND_KEYS).merge(
            "options" => as_hashes(round["options"]).map { |option| comparison_slice(option, COMPARISON_OPTION_KEYS) }
          )
        end
      )
    end

    # The named keys of a comparison entry that are present, each reduced to a
    # scalar: the text fields to a String (anything else becomes nil), the
    # others (ids, numbers, flags) to a String, Numeric or boolean. An Array or
    # Hash from the platform never gets stored.
    def comparison_slice(value, keys)
      slice(value, keys).to_h do |key, entry|
        [key, COMPARISON_TEXT_KEYS.include?(key) ? string_or_nil(entry) : scalar_or_nil(entry)]
      end
    end

    def scalar_or_nil(value)
      value if value.nil? || value.is_a?(String) || value.is_a?(Numeric) || value == true || value == false
    end

    def integer_or_zero(value)
      value.is_a?(Numeric) || value.is_a?(String) ? value.to_i : 0
    end

    def comparison_period(period)
      return [nil, nil] unless period.is_a?(Array)

      from, to = period.first(2)

      [string_or_nil(from), string_or_nil(to)]
    end

    def crosstab_copy(table)
      slice(table, CROSSTAB_KEYS).merge(
        "options" => as_hashes(table["options"]).map { |option| slice(option, %w[id label]) },
        "rows" => as_hashes(table["rows"]).map { |row| crosstab_row_copy(row) },
        "highlight" => highlight_copy(table["highlight"])
      )
    end

    def crosstab_row_copy(row)
      slice(row, CROSSTAB_ROW_KEYS).merge("counts" => Array(row["counts"]).map(&:to_i))
    end

    # nil when the table has no largest difference.
    def highlight_copy(highlight)
      return nil unless highlight.is_a?(Hash)

      slice(highlight, HIGHLIGHT_KEYS).merge(
        "high" => slice(highlight["high"], HIGHLIGHT_ROW_KEYS),
        "low" => slice(highlight["low"], HIGHLIGHT_ROW_KEYS)
      )
    end

    def wordcloud_copy(entry)
      wordcloud = as_hash(entry["wordcloud"])
      words = as_hashes(wordcloud["words"]).map { |word| slice(word, %w[word count]) }

      {
        "question_id" => entry["question_id"],
        "wordcloud" => slice(wordcloud, WORDCLOUD_KEYS).merge("words" => words)
      }
    end

    # The places with at least one answer: each place of a box, and online as
    # one place (as in the chart of the places), so online answers alone are 1.
    def places_count(results)
      as_hashes(results["channels"]).count do |channel|
        %w[device web].include?(channel["source"]) && channel["count"].to_i.positive?
      end
    end

    # The days with answers over the whole run, from the hourly counts (the
    # platform's daily window covers only the last 14 days).
    def days_count(results)
      Mitmachbox::RunDays.call(results)[:counts].count(&:positive?)
    end

    def version_languages(version)
      version["languages"].is_a?(Array) ? version["languages"].map(&:to_s) : []
    end

    def string_or_nil(value)
      value.is_a?(String) ? value : nil
    end

    def as_hash(value)
      value.is_a?(Hash) ? value : {}
    end

    def as_hashes(value)
      Array(value).select { |entry| entry.is_a?(Hash) }
    end

    def slice(value, keys)
      as_hash(value).slice(*keys)
    end
end
