# Themes of a Mitmachbox phase's free texts with the Consul AI (CON-3434), one
# model call per open question. The only AI run that sends citizens' words, so
# its rules are enforced here (they are those of the platform's own theme run):
#
# - The caller gates (phase switch, AI available). Every text arrives already
#   scrubbed (Mitmachbox::OpenAnswerTexts).
# - Each text goes as exactly { id, text } under the question's prompt: `id`
#   the run-local number, no platform id, source, place, date or device.
# - A question with fewer than MIN_TEXTS texts gets no themes and no call.
# - The model's ids are mapped back by the server: unknown ids are dropped, a
#   repeated id counts once, so a count never exceeds the texts sent.
# - Titles and summaries are the model's own words and get the care of a text:
#   scrubbed again, cut, checked against the texts sent. A summary that copies
#   COPY_WORDS consecutive words of a text is dropped, a copied title becomes
#   "Thema N"; both and any digit mark the theme "unverified" (every count is
#   the server's, the instructions forbid figures).
# - Only title, summary, count and the flag are returned: no text, no id, no
#   quote.
#
#   Mitmachbox::OpenAnswerThemes.new(projekt_phase, Mitmachbox::OpenAnswerTexts.new(...).call).call
#   # => [{ "question_id" => 11, "prompt" => "Was fehlt?", "total" => 41, "analysed" => 41, "skipped" => nil,
#   #       "themes" => [{ "title" => "Mehr Sitzplätze", "summary" => "...", "count" => 12, "unverified" => true }] }]
#   # => nil when every model call failed: the caller keeps the previous value
#
# A failed call (error, unusable answer, no valid theme) leaves its question
# out and is logged with the error class only: a provider error can echo the
# prompt, which holds citizens' texts.
class Mitmachbox::OpenAnswerThemes
  FEATURE = "mitmachbox.open_answer_themes".freeze
  REQUEST_TIMEOUT = 120
  MIN_TEXTS = 10
  MAX_THEMES = 8
  TITLE_MAX = 60
  SUMMARY_MAX = 250
  # A title or summary sharing this many consecutive words with a text sent to
  # the model copies a citizen's words (case and punctuation ignored).
  COPY_WORDS = 6

  INSTRUCTIONS = <<~TEXT.freeze
    Du wertest eigene Antworten (Freitexte) aus einer Bürgerbeteiligung einer
    Kommune aus. Du bekommst eine Frage und eine Liste von Texten, je mit id und text.

    Bündle die Texte zu 3 bis 8 Themen. Schreibe immer auf Deutsch, auch wenn
    Texte in anderen Sprachen sind; nimm sie genauso in die Themen auf.

    Regeln:
    - title: kurz und sachlich, höchstens 60 Zeichen.
    - summary: 1 bis 2 Sätze, was die Menschen zu dem Thema schreiben. Keine
      Zahlen, keine Namen, keine wörtlichen Zitate, nichts, was nicht in den
      Texten steht.
    - text_ids: die ids aller Texte, die zu dem Thema gehören. Ein Text darf
      in mehreren Themen stehen.
    - „[entfernt]“ steht für entfernte Namen oder Kontaktdaten. Errate nichts.
  TEXT

  SCHEMA = {
    type: "object",
    additionalProperties: false,
    required: %w[themes],
    properties: {
      themes: {
        type: "array",
        description: "3 bis 8 Themen.",
        items: {
          type: "object",
          additionalProperties: false,
          required: %w[title summary text_ids],
          properties: {
            title: { type: "string", description: "Kurzer Titel des Themas, höchstens 60 Zeichen." },
            summary: { type: "string", description: "1 bis 2 Sätze, was die Menschen zu diesem Thema schreiben. Ohne Zahlen." },
            text_ids: { type: "array", items: { type: "integer" }, description: "Die ids aller Texte zu diesem Thema." }
          }
        }
      }
    }
  }.freeze

  class Unusable < StandardError; end

  def initialize(projekt_phase, questions)
    @projekt_phase = projekt_phase
    @questions = questions
  end

  def call
    called = 0
    results = @questions.filter_map do |question|
      next skipped(question) if question[:texts].size < MIN_TEXTS

      called += 1
      question_result(question)
    end

    return if called.positive? && results.none? { |entry| entry["skipped"].nil? }

    results
  end

  private

    def skipped(question)
      entry(question, analysed: 0, skipped: "too_few", themes: [])
    end

    def entry(question, analysed:, skipped:, themes:)
      { "question_id" => question[:question_id], "prompt" => question[:prompt], "total" => question[:total],
        "analysed" => analysed, "skipped" => skipped, "themes" => themes }
    end

    def question_result(question)
      texts = question[:texts]
      raw = ask(question)
      themes = finish(raw, texts)
      raise Unusable if themes.empty?

      entry(question, analysed: texts.size, skipped: nil, themes: themes)
    rescue StandardError => e
      Rails.logger.warn("[Mitmachbox AI] #{FEATURE} failed: #{e.class.name}")
      nil
    end

    # The model's themes as { title, summary, ids } with valid unique ids only.
    def ask(question)
      chat = ::Ai::RubyLlmFactory
             .chat_with_json_output(SCHEMA, feature: FEATURE, request_timeout: REQUEST_TIMEOUT)
             .with_instructions(::Ai::EvaluationContext.prepend_to(INSTRUCTIONS, @projekt_phase.projekt))
      answer = ::Ai::StructuredOutput.content_of(chat.ask(prompt_for(question)))
      raise Unusable unless answer.is_a?(Hash)

      known = question[:texts].pluck(:local).to_set
      Array(answer["themes"]).filter_map do |raw|
        next unless raw.is_a?(Hash)

        ids = Array(raw["text_ids"]).select { |id| id.is_a?(Integer) && known.include?(id) }.uniq
        { title: raw["title"].to_s, summary: raw["summary"].to_s, ids: ids } if ids.any?
      end
    end

    def prompt_for(question)
      payload = question[:texts].map { |text| { id: text[:local], text: text[:text] } }
      "Frage: #{question[:prompt]}\n\nTexte (JSON):\n#{JSON.pretty_generate(payload)}"
    end

    # The stored themes: largest first, at most MAX_THEMES, the wording
    # scrubbed and checked against the texts sent.
    def finish(themes, texts)
      sent = word_runs(texts.pluck(:text))
      themes.reject { |theme| clean(theme[:title], TITLE_MAX).empty? }
            .sort_by.with_index { |theme, index| [-theme[:ids].size, index] }
            .first(MAX_THEMES)
            .each_with_index.map { |theme, index| stored(theme, sent, index + 1) }
    end

    def stored(theme, sent, number)
      title = clean(theme[:title], TITLE_MAX)
      summary = clean(theme[:summary], SUMMARY_MAX)
      unverified = false
      if copied?(summary, sent)
        summary = ""
        unverified = true
      end
      title_copied = copied?(title, sent)
      if title_copied
        title = "Thema #{number}"
        unverified = true
      end
      # The stand-in title's own number is not a figure.
      unverified ||= figures?(title_copied ? "" : title, summary)

      { "title" => title, "summary" => summary, "count" => theme[:ids].size }.tap do |result|
        result["unverified"] = true if unverified
      end
    end

    # A model's wording: scrubbed, then cut to `limit`.
    def clean(value, limit)
      fit(Mitmachbox::OpenAnswerScrubber.scrub(value.to_s).text, limit)
    end

    # The text within `limit` characters, cut at a word with an ellipsis.
    def fit(value, limit)
      text = value.to_s.squish
      return text if text.length <= limit

      cut = text[0, limit - 1]
      space = cut.rindex(" ")
      "#{(space && space > limit / 2 ? cut[0, space] : cut).rstrip}…"
    end

    # Every run of COPY_WORDS consecutive words of `texts`, as a Set.
    def word_runs(texts)
      texts.each_with_object(Set.new) { |text, runs| words(text).each_cons(COPY_WORDS) { |run| runs << run } }
    end

    def copied?(text, runs)
      words(text).each_cons(COPY_WORDS).any? { |run| runs.include?(run) }
    end

    def words(text) = text.to_s.downcase.scan(/[\p{L}\p{N}]+/)

    def figures?(*texts) = texts.any? { |text| text.to_s.match?(/\d/) }
end
