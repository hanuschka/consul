# The key findings of a Mitmachbox phase in Consul's format
# (ProjektEvaluation data["key_findings"]): the model writes them from the
# numbers of the phase only (Mitmachbox::EvaluationAiMaterial), the number
# check of Mitmachbox::EvaluationAiRequest flags what the material does not
# back.
#
#   Mitmachbox::EvaluationAiFindings.new(projekt_phase, stats, themes: open_answer_themes).call
#   # => [{ "label" => "Zufriedenheit", "title" => "...", "body" => "...", "sentiment" => "positive",
#   #       "references" => [], "unverified" => true }]   (at most 4; "unverified" only when set)
#   # => []  for empty material, without a model call
#   # => nil when the request fails or yields nothing usable: the caller keeps what it had
#
# themes (optional) are the free-text themes of the same run; only their titles
# and counts reach the model (see Mitmachbox::EvaluationAiMaterial).
#
# References stay empty: a box answer has no citable id or URL.
class Mitmachbox::EvaluationAiFindings
  FEATURE = "mitmachbox.phase_key_findings".freeze
  MAX_FINDINGS = 4
  CHECKED_FIELDS = %w[label title body].freeze
  VALID_SENTIMENTS = ::ProjektEvaluations::GeneratePhaseKeyFindings::VALID_SENTIMENTS
  PROMPT = "Schreibe die zentralen Erkenntnisse zu dieser Phase aus dem Material.".freeze

  def initialize(projekt_phase, stats, themes: nil)
    @projekt_phase = projekt_phase
    @material = Mitmachbox::EvaluationAiMaterial.new(stats, projekt_phase: projekt_phase, themes: themes)
  end

  def call
    return [] if @material.empty?

    result = request.call(PROMPT) { |answer| texts(answer) }
    return if result.nil?

    findings = findings_of(result[:answer], result[:unverified])
    findings.presence
  end

  private

    def request
      Mitmachbox::EvaluationAiRequest.new(
        material: @material, feature: FEATURE, instructions: instructions, projekt: @projekt_phase.projekt, schema: schema
      )
    end

    def instructions
      <<~TEXT
        Du schreibst die „Zentralen Erkenntnisse“ für die Auswertung einer Phase mit Mitmachbox-Befragung in einem Beteiligungsprojekt. Leser ist die Verwaltung.
        Sprache der Texte (output language): #{::Ai::OutputLanguage.name_for(I18n.locale)}.

        Schreibe bis zu #{MAX_FINDINGS} Erkenntnisse, die wichtigsten und verschiedensten, die wichtigste zuerst. Gib keine festen Kategorien vor, leite sie aus den Zahlen ab.

        Jede Erkenntnis hat:
        - label: ein Thema in 1 bis 3 Wörtern
        - title: eine Überschrift mit 3 bis 8 Wörtern
        - body: 1 bis 3 Sätze. Setze Zahlen in <strong>-Tags. Sonst kein HTML und kein Markdown.
        - sentiment: #{VALID_SENTIMENTS.join(", ")}. "positive" für ein überwiegend gutes Ergebnis, "negative" für ein überwiegend schlechtes, "warning" für eine Auffälligkeit oder ein Handlungsfeld, "primary" für eine neutrale Beschreibung.
      TEXT
    end

    def schema
      {
        type: "object",
        additionalProperties: false,
        properties: {
          findings: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              properties: {
                label: { type: "string", description: "Thema in 1 bis 3 Wörtern" },
                title: { type: "string", description: "Überschrift mit 3 bis 8 Wörtern" },
                body: { type: "string", description: "1 bis 3 Sätze, Zahlen in <strong>-Tags" },
                sentiment: { type: "string", enum: VALID_SENTIMENTS }
              },
              required: %w[label title body sentiment]
            }
          }
        },
        required: %w[findings]
      }
    end

    def items(answer)
      answer["findings"].is_a?(Array) ? answer["findings"] : []
    end

    # The texts the number check reads, by the position the model gave them.
    def texts(answer)
      items(answer).each_with_index.flat_map do |item, index|
        item.is_a?(Hash) ? CHECKED_FIELDS.map { |field| ["#{index}.#{field}", item[field]] } : []
      end.to_h
    end

    def checked_keys(index)
      CHECKED_FIELDS.map { |field| "#{index}.#{field}" }
    end

    def findings_of(answer, unverified)
      items(answer).each_with_index.filter_map { |item, index| finding(item, index, unverified) }.first(MAX_FINDINGS)
    end

    def finding(item, index, unverified)
      return unless item.is_a?(Hash)

      sentiment = item["sentiment"].to_s
      body = item["body"].to_s.strip
      return if body.blank? || VALID_SENTIMENTS.exclude?(sentiment)

      {
        "label" => item["label"].to_s.strip,
        "title" => item["title"].to_s.strip,
        "body" => body,
        "sentiment" => sentiment,
        "references" => []
      }.tap { |finding| finding["unverified"] = true if (unverified & checked_keys(index)).any? }
    end
end
