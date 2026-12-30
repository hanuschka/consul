# The material the AI of a Mitmachbox phase gets: the stored statistics
# (ProjektPhaseEvaluation data["stats"], see Mitmachbox::EvaluationStats) as
# German facts, in the shape of the platform's report facts. Numbers only.
#
# Every field is copied by name. Nothing is sliced from the stored hash, so a
# key this class does not name never reaches a model: no word of a word cloud,
# no free text, no id, no survey id, no version number. A free text appears as
# its count (freitexte_anzahl). Admin-authored texts (question prompts, option
# labels, round titles, place names) and the platform's comparison hints pass.
#
# With the phase's switch for free-text analysis on and themes given (the
# stored or fresh ProjektPhaseEvaluation data["open_answer_themes"]), the
# titles and counts of the themes join as "freitext_themen" (the question's
# prompt, how many of its texts were analysed, per theme the title and the
# count). Never a theme summary, the tone or a text. Without themes or with the
# switch off the key is absent and the material is as before.
#
# Under PERSON_MIN answers a demographic answer, a language or a crosstab
# row describes single people. Then the material leaves out the demographic
# questions, the languages and the crosstabs, and the comparison leaves out
# its demographic questions as soon as one of its rounds is that small.
#
# Reading is tolerant like the stored stats: string or symbol keys, a missing
# key reads as empty, and stats that are unlinked, unpublished or without
# responses are empty material (#empty?, #to_h is {}).
class Mitmachbox::EvaluationAiMaterial
  # A group under this many people is a tendency (the platform's SMALL_GROUP).
  SMALL_GROUP = 10
  # Under this many answers no feature of a person reaches the model.
  PERSON_MIN = 5
  LANGUAGE_SCOPE = "adm.projekts.phases.mitmachbox_results.language_names".freeze
  QUESTION_TYPES = {
    "single_choice" => "Einfachauswahl",
    "multiple_choice" => "Mehrfachauswahl",
    "rating" => "Bewertung 1–5"
  }.freeze
  DATE_FORMAT = "%d.%m.%Y".freeze

  def initialize(stats, projekt_phase:, themes: nil)
    @stats = stats.is_a?(Hash) ? ActiveSupport::HashWithIndifferentAccess.new(stats) : {}
    @projekt_phase = projekt_phase
    @themes = themes
  end

  def empty?
    @stats.blank? || @stats[:linked] != true || @stats[:published] != true || @stats[:responses_total].to_i <= 0
  end

  def to_h
    @to_h ||= freeze_deep(empty? ? {} : build)
  end

  private

    def build
      results = hash_of(@stats[:results])
      report = hash_of(@stats[:report])
      places = places_of(results)
      languages = languages_of(results)
      crosstabs = few_people? ? [] : hashes(report[:crosstabs]).map { |table| crosstab(table) }
      comparison = comparison(report[:comparison])
      questions = hashes(results[:questions])
      questions = questions.reject { |question| demographic?(question) } if few_people?

      {
        "phase" => text(@projekt_phase&.title),
        "stand" => running? ? "laufend" : "abgeschlossen",
        "zeitraum" => period(results[:first_captured_at], results[:last_captured_at]),
        "antworten_gesamt" => @stats[:responses_total].to_i,
        "antworten_mitmachbox" => @stats[:responses_device].to_i,
        "antworten_online" => @stats[:responses_web].to_i,
        "erhebungsorte_anzahl" => device_places_count(results).then { |count| count if count.positive? },
        "erhebungsorte" => places.presence,
        "tage_mit_antworten" => @stats[:days_count].to_i,
        "sprachen" => (languages.presence unless few_people?),
        "fragen_anzahl" => questions.size,
        "fragen" => questions.map { |question| question(question) },
        "freitext_themen" => theme_facts.presence,
        "kreuztabellen" => crosstabs.presence,
        "vergleich" => comparison
      }.compact
    end

    def running?
      end_date = @projekt_phase&.end_date

      end_date.blank? || end_date >= Time.zone.today
    end

    # [first, last] as German dates; nil when neither capture is known.
    def period(first, last)
      days = [german_date(first), german_date(last)]

      days if days.any?
    end

    def german_date(value)
      return unless value.is_a?(String)

      Time.iso8601(value).in_time_zone(Mitmachbox.time_zone).strftime(DATE_FORMAT)
    rescue ArgumentError
      nil
    end

    def places_of(results)
      hashes(results[:channels]).filter_map do |channel|
        count = channel[:count].to_i
        next unless count.positive?

        { "ort" => channel_label(channel), "antworten" => count }
      end
    end

    # Mitmachbox locations only: "Online" is a channel in the list but not a
    # place here (the key figure places_count counts it as one).
    def device_places_count(results)
      hashes(results[:channels]).count { |channel| channel[:source] == "device" && channel[:count].to_i.positive? }
    end

    def channel_label(channel)
      return "Online" if channel[:source] == "web"

      location = text(channel[:location])

      location ? "Mitmachbox · #{location}" : "Mitmachbox ohne Standort"
    end

    def languages_of(results)
      hashes(results[:languages]).filter_map do |entry|
        count = entry[:count].to_i
        code = text(entry[:language])
        next unless count.positive? && code

        { "sprache" => language_name(code), "antworten" => count }
      end
    end

    def language_name(code)
      I18n.t("#{LANGUAGE_SCOPE}.#{code}", locale: :de, default: code)
    end

    def few_people?
      @stats[:responses_total].to_i < PERSON_MIN
    end

    def report_questions
      @report_questions ||= hashes(hash_of(@stats[:report])[:questions])
    end

    def demographic?(question)
      report_questions.any? { |entry| entry[:id] == question[:id] && entry[:demographic].present? }
    end

    def demographic_lineage_keys
      report_questions.select { |entry| entry[:demographic].present? }
                      .filter_map { |entry| entry[:lineage_key] }
    end

    def question(question)
      base = question[:answered].to_i
      demographic = demographic?(question)

      {
        "frage" => text(question[:prompt]),
        "typ" => QUESTION_TYPES.fetch(question[:question_type], text(question[:question_type])),
        "beantwortet_von" => base,
        "gestellt_an" => question[:reached].to_i,
        "demografisch" => (true if demographic),
        "freitexte_anzahl" => question[:open_answer_count].to_i,
        "antworten" => hashes(question[:options]).map do |option|
          { "option" => text(option[:label]), "anzahl" => option[:count].to_i, "prozent" => percent(option[:count], base) }
        end
      }.compact
    end

    # Titles and counts of the stored themes per question; questions without a
    # theme (too few texts) are left out. Empty with the switch off.
    def theme_facts
      return [] if @themes.blank? || !@projekt_phase&.ai_open_answers?

      hashes(hash_of(@themes)[:questions]).filter_map do |question|
        themes = hashes(question[:themes]).filter_map { |theme| theme_fact(theme) }
        next if themes.empty?

        { "frage" => text(question[:prompt]), "ausgewertet" => question[:analysed].to_i, "themen" => themes }.compact
      end
    end

    def theme_fact(theme)
      title = text(theme[:title])

      { "titel" => title, "anzahl" => theme[:count].to_i } if title
    end

    def crosstab(table)
      options = hashes(table[:options])

      {
        "merkmal" => text(table[:by_label]),
        "frage" => text(table[:question_prompt]),
        "zeilen" => hashes(table[:rows]).map { |row| crosstab_row(row, options) },
        "groesster_unterschied" => highlight(table[:highlight])
      }.compact
    end

    def crosstab_row(row, options)
      counts = row[:counts].is_a?(Array) ? row[:counts] : []
      people = row[:n].to_i

      {
        "gruppe" => text(row[:label]),
        "n" => people,
        "kleine_gruppe" => people < SMALL_GROUP,
        "anteile" => options.each_with_index.map do |option, index|
          { "option" => text(option[:label]), "prozent" => percent(counts[index], people) }
        end
      }
    end

    def highlight(highlight)
      highlight = hash_of(highlight)
      high = hash_of(highlight[:high])
      low = hash_of(highlight[:low])
      return if high.blank? || low.blank?

      {
        "antwort" => text(highlight[:option_label]),
        "hoechster_anteil" => highlight_row(high),
        "niedrigster_anteil" => highlight_row(low),
        "unterschied_prozentpunkte" => high[:percent].to_i - low[:percent].to_i
      }
    end

    def highlight_row(row)
      { "gruppe" => text(row[:label]), "prozent" => row[:percent].to_i, "anzahl" => row[:count].to_i, "n" => row[:n].to_i }
    end

    def comparison(comparison)
      return unless comparison.is_a?(Hash)

      comparison = ActiveSupport::HashWithIndifferentAccess.new(comparison)
      rounds = hashes(comparison[:rounds])
      return if rounds.empty?

      titles = rounds.to_h { |round| [round[:survey_id], round_title(round)] }
      questions = hashes(comparison[:questions])
      if few_people? || rounds.any? { |round| round[:responses_total].to_i < PERSON_MIN }
        hidden = demographic_lineage_keys
        questions = questions.reject { |question| hidden.include?(question[:lineage_key]) }
      end

      {
        "runden" => rounds.map do |round|
          { "titel" => round_title(round), "zeitraum" => round_period(round[:period]), "antworten" => round[:responses_total].to_i }
        end,
        "fragen" => questions.map { |question| compared_question(question, titles) },
        "hinweise" => hashes(comparison[:hints]).filter_map { |hint| text(hint[:text]) },
        "repraesentativ" => text(comparison[:representative_note])
      }.compact
    end

    def round_title(round)
      text(round[:title]) || "Runde #{round[:round_number].to_i}"
    end

    def round_period(period)
      days = Array(period).first(2).map do |day|
        Date.iso8601(day).strftime(DATE_FORMAT) if day.is_a?(String)
      rescue ArgumentError
        nil
      end

      days if days.any?
    end

    def compared_question(question, titles)
      {
        "frage" => text(question[:prompt]),
        "typ" => QUESTION_TYPES.fetch(question[:question_type], text(question[:question_type])),
        "runden" => hashes(question[:rounds]).map { |round| compared_round(round, titles) }
      }.compact
    end

    def compared_round(round, titles)
      {
        "runde" => titles[round[:survey_id]],
        "beantwortet_von" => round[:answered].to_i,
        "kleine_gruppe" => (round[:small] == true),
        "mittelwert" => (round[:mean] if round[:mean].is_a?(Numeric)),
        "antworten" => hashes(round[:options]).map do |option|
          {
            "option" => text(option[:label]),
            "prozent" => (option[:percent] if option[:percent].is_a?(Numeric)),
            "veraenderung_pp" => signed(option[:delta_pp])
          }.compact
        end
      }.compact
    end

    # A change in points as a signed string ("+13", "−4"): the number check
    # reads the digits of a string, whatever the sign.
    def signed(points)
      return unless points.is_a?(Numeric)
      return "0" if points.zero?

      points.positive? ? "+#{points}" : "−#{points.abs}"
    end

    # Whole percent of the people who answered; 0 without a base.
    def percent(part, whole)
      whole.to_i.positive? ? (part.to_i * 100.0 / whole.to_i).round : 0
    end

    def text(value)
      value.is_a?(String) ? value.squish.presence : nil
    end

    def hash_of(value)
      value.is_a?(Hash) ? ActiveSupport::HashWithIndifferentAccess.new(value) : {}
    end

    def hashes(value)
      return [] unless value.is_a?(Array)

      value.select { |entry| entry.is_a?(Hash) }.map { |entry| ActiveSupport::HashWithIndifferentAccess.new(entry) }
    end

    def freeze_deep(value)
      case value
      when Hash then value.each_value { |entry| freeze_deep(entry) }.freeze
      when Array then value.each { |entry| freeze_deep(entry) }.freeze
      else value.freeze
      end
    end
end
