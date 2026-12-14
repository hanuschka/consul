# Drafts the texts of the project board with the Consul AI and suggests one of
# the twelve styles, so the platform's own AI never runs for Consul customers.
# One request; the answer only fills the form of the Tafel tab, it is saved
# when the admin saves.
#
#   Mitmachbox::DraftTafelTexts.call(projekt_phase: phase, limits: limits, questions: questions)
#   # => Result(content: { "headline" => "…", … }, style_direction: "klar")
#
# limits are the platform project's content_limits, questions the German
# prompts of the survey. Every text is cut to its limit at a word boundary; an
# unknown style becomes klar. The address printed on the board (printed_url) is
# never drafted: the model does not know the real one, so the content has no
# such key. Raises Unavailable when the AI cannot be reached (the original
# message is logged).
class Mitmachbox::DraftTafelTexts
  class Unavailable < StandardError; end

  Result = Struct.new(:content, :style_direction)

  FEATURE = "mitmachbox.tafel_draft".freeze
  ENGINE_ERRORS = Mitmachbox::TranslateVersionTexts::ENGINE_ERRORS
  AI_TIMEOUT_SECONDS = Mitmachbox::TranslateVersionTexts::AI_TIMEOUT_SECONDS

  STYLES = %w[amtlich klar elegant foto hintergrundbild karte frage freundlich gespraech plakativ verspielt jugend].freeze
  DEFAULT_STYLE = "klar".freeze
  PAGE_TEXT_MAX = 4000
  SECONDS_PER_QUESTION = 20
  DURATION_RANGE = (1..20)

  # Platform caps (TafelContent::LIMITS), used when the project carries none.
  FALLBACK_LIMITS = {
    "platform_header" => 40, "headline" => 60, "thema" => 320, "online_hinweis" => 180,
    "leitfragen" => 2, "leitfrage" => 90
  }.freeze
  TEXT_KEYS = %w[platform_header headline thema online_hinweis].freeze

  SCHEMA = {
    type: "object", additionalProperties: false,
    required: %w[platform_header headline leitfragen thema online_hinweis printed_url dauer_minuten style_direction],
    properties: {
      platform_header: { type: "string" },
      headline: { type: "string" },
      leitfragen: { type: "array", items: { type: "string" } },
      thema: { type: "string" },
      online_hinweis: { type: "string" },
      printed_url: { type: "string" },
      dauer_minuten: { type: "integer" },
      style_direction: { type: "string", enum: STYLES }
    }
  }.freeze

  INSTRUCTIONS = <<~TEXT.freeze
    You write the texts of a printed A2 participation board that stands next to a small voting box in a public place. People read it in passing, from two metres away.
    Write German. Address readers with "Sie". Plain, everyday words; no jargon, no exclamation marks, no emoji.
    platform_header: the name of the organisation or the participation platform. headline: what this participation is about, as a short invitation. thema: two or three sentences on what is being decided and why the opinion matters. leitfragen: up to two questions that make people stop; they must not repeat the box questions word for word. online_hinweis: one sentence that people can also take part online. dauer_minuten: how long answering on the box takes, from the number of questions (about 20 seconds per question, at least 1).
    Respect max_chars of every field. Choose style_direction from the list that fits the topic and the organisation.
  TEXT

  def self.call(projekt_phase:, limits:, questions:)
    new(projekt_phase: projekt_phase, limits: limits, questions: questions).call
  end

  def initialize(projekt_phase:, limits:, questions:)
    @projekt_phase = projekt_phase
    @limits = limits.to_h
    @questions = Array(questions).map { |question| question.to_s.squish }.compact_blank
  end

  def call
    answer = Ai::SingleTurn.json(
      schema: SCHEMA, instructions: INSTRUCTIONS, input: input, feature: FEATURE, timeout_seconds: AI_TIMEOUT_SECONDS
    )
    raise Unavailable, "The AI answered without a draft" unless answer.is_a?(Hash)

    answer = answer.stringify_keys
    Result.new(content_from(answer), style_from(answer))
  rescue *ENGINE_ERRORS => e
    Rails.logger.error("[Mitmachbox] board draft failed: #{e.class} - #{e.message}")

    raise Unavailable, e.message
  end

  private

    def input
      JSON.generate(
        organisation: Setting["org_name"].to_s.squish,
        projekt_title: projekt.title.to_s.squish,
        subtitle: survey_attributes.description,
        page_text: page_text,
        start_date: @projekt_phase.start_date&.iso8601,
        end_date: @projekt_phase.end_date&.iso8601,
        box_questions: @questions,
        style_directions: STYLES,
        max_chars: max_chars
      )
    end

    def max_chars
      TEXT_KEYS.index_with { |key| limit(key) }.merge("leitfragen" => leitfragen_count, "leitfrage" => limit("leitfrage"))
    end

    # The project page as plain text: tags out, whitespace squished, cut.
    def page_text
      html = projekt.page_content.to_s.gsub(%r{<br\s*/?>|</(p|h\d|li)>}i, " ")
      text = ActionController::Base.helpers.strip_tags(html).squish

      Mitmachbox::WordCut.call(text, PAGE_TEXT_MAX)
    end

    def content_from(answer)
      content = TEXT_KEYS.index_with { |key| Mitmachbox::WordCut.call(answer[key], limit(key)) }
      content["leitfragen"] = leitfragen_from(answer["leitfragen"])
      content["dauer_minuten"] = duration_from(answer["dauer_minuten"])
      content
    end

    def leitfragen_from(value)
      Array(value).filter_map { |text| Mitmachbox::WordCut.call(text, limit("leitfrage")).presence }.first(leitfragen_count)
    end

    # Within the range the platform accepts; twenty seconds per question when
    # the answer is no number.
    def duration_from(value)
      number = Integer(value.to_s, 10, exception: false)
      number ||= ((@questions.size * SECONDS_PER_QUESTION) / 60.0).ceil

      number.clamp(DURATION_RANGE.min, DURATION_RANGE.max)
    end

    def style_from(answer)
      style = answer["style_direction"].to_s

      STYLES.include?(style) ? style : DEFAULT_STYLE
    end

    def leitfragen_count
      count = Integer(@limits["leitfragen"].to_s, 10, exception: false)

      count&.positive? ? count : FALLBACK_LIMITS["leitfragen"]
    end

    def limit(key)
      value = Integer(@limits[key].to_s, 10, exception: false)

      value&.positive? ? value : FALLBACK_LIMITS.fetch(key)
    end

    def projekt
      @projekt_phase.projekt
    end

    def survey_attributes
      @survey_attributes ||= Mitmachbox::SurveyAttributes.new(@projekt_phase)
    end
end
