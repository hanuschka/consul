# Machine translation of a Mitmachbox survey version's questions and options
# into one language, done in Consul (DeepL or the Consul AI) because the
# platform's own AI must never run for Consul customers. It reads the version
# detail as the management API returns it and takes only the texts of that
# language that are not "current" (stale, missing, or the language absent), in
# survey order: each question, then its options.
#
#   Mitmachbox::TranslateVersionTexts.call(detail: detail, lang: "tr")
#   # => Result(texts: { "q:12" => "…" },
#   #           suggestions: { "o:40" => "…" },
#   #           errors: { "o:40" => "Zu lang für die Box, bitte kürzen." })
#
# texts is what can be stored. suggestions keeps an answer a person has to
# shorten (Leichte Sprache over the box length), with its message in errors.
# Raises Unavailable when no engine is available or the engine cannot be
# reached (the original message is logged).
class Mitmachbox::TranslateVersionTexts
  class Unavailable < StandardError; end

  Result = Struct.new(:texts, :suggestions, :errors)

  # One text to translate. german is the text as the platform holds it, source
  # is what DeepL gets (the multiple-choice hint is the box's to show).
  Item = Struct.new(:key, :kind, :german, :source)

  EASY_LANGUAGE = Mitmachbox::TranslationEngine::EASY_LANGUAGE
  FEATURE = "mitmachbox.translate".freeze
  EASY_FEATURE = "mitmachbox.easy_language".freeze
  MISSING_ERROR = "Die Übersetzung fehlt in der Antwort.".freeze
  TOO_LONG_FOR_BOX_ERROR = "Zu lang für die Box, bitte kürzen.".freeze

  # Errors that mean the engine cannot be reached or refused the request.
  # Programming errors are not in this list and surface as they are. A run
  # over AI_TIMEOUT_SECONDS ends as Faraday::TimeoutError (ruby_llm),
  # OpenaiApi::Error (Responses API) or a socket timeout.
  ENGINE_ERRORS = [
    Deepl::Error, OpenaiApi::Error, RubyLLM::Error, RubyLLM::ConfigurationError,
    RubyLLM::ModelNotFoundError, Faraday::Error, Timeout::Error, Errno::ETIMEDOUT
  ].freeze

  # The admin waits for the machine run in the request; the AI gets this long.
  AI_TIMEOUT_SECONDS = 45

  ENGLISH_NAMES = {
    "ls" => "Easy German", "en" => "English", "tr" => "Turkish", "uk" => "Ukrainian", "ru" => "Russian",
    "pl" => "Polish", "ro" => "Romanian", "hr" => "Croatian", "sq" => "Albanian", "bg" => "Bulgarian",
    "it" => "Italian", "fr" => "French", "es" => "Spanish", "nl" => "Dutch", "cs" => "Czech"
  }.freeze

  SCHEMA = {
    type: "object", additionalProperties: false, required: ["items"],
    properties: {
      items: {
        type: "array",
        items: {
          type: "object", additionalProperties: false, required: %w[id text],
          properties: { id: { type: "string" }, text: { type: "string" } }
        }
      }
    }
  }.freeze

  # The platform's SurveyTranslation::INSTRUCTIONS, with the target language
  # named in the first line (the platform names it in the request instead).
  INSTRUCTIONS = <<~TEXT.freeze
    You translate the questions and answer options of a public survey from German into TARGET_LANGUAGE.
    People answer it on a small e-paper box in a public place (a market square, a library) and online.

    Rules:
    - Keep the meaning exactly. Do not add, explain or leave out anything.
    - Use plain, everyday language that anyone understands.
    - Address people with the usual polite form of the target language (like German "Sie").
    - Keep each text about as long as the German. A question ("kind": "question") has at most
      #{Mitmachbox::TextLimits::MAX['question']} characters, an answer option ("kind": "option") at most
      #{Mitmachbox::TextLimits::MAX['option']} characters; "max_chars" gives the limit of each item.
    - Do not add a multiple-choice hint (that several answers are possible); if the German has one,
      such as "(Mehrere Antworten möglich)", leave it out. The box shows that hint itself.
    - Keep numbers, names and units as they are.
    - Use plain punctuation. No arrows, emoji or other symbols.
    - Answer every item exactly once, with its id.
  TEXT

  # The platform's SurveyTranslation::EASY_INSTRUCTIONS: Leichte Sprache after
  # the rules of the Netzwerk Leichte Sprache and the basics of DIN SPEC 33429.
  # What does not fit is not cut by the AI but left to a person.
  EASY_INSTRUCTIONS = <<~TEXT.freeze
    You rewrite the questions and answer options of a public survey from standard German into
    Leichte Sprache (German easy language), following the rules of the Netzwerk Leichte Sprache and
    the basics of DIN SPEC 33429. The result is German. It is for people with learning difficulties
    and people who read German with difficulty. People answer on a small e-paper box in a public place
    and online; the box has little room.

    Rules of Leichte Sprache:
    - Short sentences. One statement per sentence.
    - Common, everyday words. Always the same word for the same thing.
    - No foreign words, no technical terms, no abbreviations (write "zum Beispiel", not "z. B.").
    - Active voice, not passive.
    - Avoid negations where possible. Say what is, not what is not.
    - Address the reader directly with "Sie".
    - Numbers as digits ("3", not "drei").
    - No genitive and no subjunctive. Avoid long compound words; if one is needed,
      separate its parts with a hyphen ("Spiel-Platz").
    - Keep the meaning. Do not add opinions or leave out what the question asks.

    Length:
    - The box shows a question ("kind": "question") with at most
      #{Mitmachbox::TextLimits::BOX['question']} characters and an answer option ("kind": "option")
      with at most #{Mitmachbox::TextLimits::BOX['option']} characters; "max_chars" gives the limit of each item.
      Write as short as the rules allow.
    - If the meaning does not fit into the limit in good Leichte Sprache, still write the text in good
      Leichte Sprache and do not cut it. A person will shorten it.

    Further:
    - Do not add a multiple-choice hint (that several answers are possible); if the German has one,
      such as "(Mehrere Antworten möglich)", leave it out. The box shows that hint itself.
    - Keep names and units as they are.
    - Use plain punctuation. No arrows, emoji or other symbols.
    - Answer every item exactly once, with its id.
  TEXT

  def self.call(detail:, lang:)
    new(detail:, lang:).call
  end

  def initialize(detail:, lang:)
    @detail = detail || {}
    @lang = lang.to_s
  end

  def call
    engine = Mitmachbox::TranslationEngine.for(@lang)
    raise Unavailable, "No translation engine is available for #{@lang}" if engine.nil?

    items = pending_items
    return Result.new({}, {}, {}) if items.empty?

    engine == :deepl ? translate_with_deepl(items) : translate_with_ai(items)
  rescue *ENGINE_ERRORS => e
    Rails.logger.error("[Mitmachbox] translation to #{@lang} failed: #{e.class} - #{e.message}")

    raise Unavailable, e.message
  end

  # The same rule as promptText in box_engine.js: only a multiple-choice
  # question, only a last parenthesis whose text starts with "mehrere" or
  # "mehrfach" (ASCII case folding, ASCII trimming).
  def self.strip_multiple_hint(prompt)
    text = ascii_trim(prompt)
    open = text.rindex("(")
    return text unless open && text.end_with?(")")

    inner = text[(open + 1)..].tr("A-Z", "a-z")
    return text unless inner.start_with?("mehrere", "mehrfach")

    ascii_trim(text[0, open])
  end

  def self.ascii_trim(text)
    text.to_s.gsub(/\A[ \t\n\v\f\r]+|[ \t\n\v\f\r]+\z/, "")
  end

  private

    def pending_items
      sorted(@detail["questions"]).flat_map do |question|
        [question_item(question), *option_items(question)]
      end.compact
    end

    def question_item(question)
      prompt = question["prompt"].to_s
      return if current?(question["prompt_i18n"]) || prompt.strip.empty?

      source = question["question_type"] == "multiple_choice" ? self.class.strip_multiple_hint(prompt) : prompt
      source = prompt if source.strip.empty?

      Item.new("q:#{question['id']}", "question", prompt, source)
    end

    def option_items(question)
      sorted(question["options"]).filter_map do |option|
        label = option["label"].to_s
        next if current?(option["label_i18n"]) || label.strip.empty?

        Item.new("o:#{option['id']}", "option", label, label)
      end
    end

    def sorted(records)
      Array(records).each_with_index.sort_by { |record, index| [record["position"].to_i, index] }.map(&:first)
    end

    def current?(i18n)
      i18n.is_a?(Hash) && i18n.dig(@lang, "state") == "current"
    end

    def translate_with_deepl(items)
      translated = Deepl::Client.new.translate(items.map(&:source), target_locale: @lang, source_locale: "de",
                                                                    mitmachbox: true)

      result = Result.new({}, {}, {})
      items.zip(Array(translated)) { |item, text| accept(result, item, text) }
      result
    end

    def translate_with_ai(items)
      answers = answers_by_id(Ai::SingleTurn.json(
        schema: SCHEMA, instructions: instructions, input: input_for(items), feature: feature,
        timeout_seconds: AI_TIMEOUT_SECONDS
      ))

      result = Result.new({}, {}, {})
      items.each do |item|
        text = answers[item.key].to_s.strip

        if text.empty?
          result.errors[item.key] = MISSING_ERROR
        elsif easy_language? && text.length > max_chars(item)
          result.suggestions[item.key] = text
          result.errors[item.key] = TOO_LONG_FOR_BOX_ERROR
        else
          result.texts[item.key] = text
        end
      end
      result
    end

    def accept(result, item, text)
      if text.to_s.strip.empty?
        result.errors[item.key] = MISSING_ERROR
      else
        result.texts[item.key] = text.to_s.strip
      end
    end

    def input_for(items)
      JSON.generate(
        items.map do |item|
          { id: item.key, kind: item.kind, text: Mitmachbox::TextLimits.normalize(item.german),
            max_chars: max_chars(item) }
        end
      )
    end

    def max_chars(item)
      if easy_language?
        Mitmachbox::TextLimits.box_length(item.kind, item.german)
      else
        Mitmachbox::TextLimits::MAX.fetch(item.kind)
      end
    end

    def answers_by_id(raw)
      return {} unless raw.is_a?(Hash)

      Array(raw["items"] || raw[:items]).each_with_object({}) do |answer, by_id|
        next unless answer.is_a?(Hash)

        id = answer["id"] || answer[:id]
        text = answer["text"] || answer[:text]
        by_id[id] ||= text if id.is_a?(String) && text.is_a?(String)
      end
    end

    def instructions
      return EASY_INSTRUCTIONS if easy_language?

      INSTRUCTIONS.sub("TARGET_LANGUAGE", ENGLISH_NAMES.fetch(@lang, @lang))
    end

    def feature
      easy_language? ? EASY_FEATURE : FEATURE
    end

    def easy_language?
      @lang == EASY_LANGUAGE
    end
end
