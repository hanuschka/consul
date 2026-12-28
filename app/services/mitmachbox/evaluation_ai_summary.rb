# The short summary of a Mitmachbox phase in Consul's format
# (ProjektEvaluation data["short_summary"]): 3 to 4 sections of plain prose,
# written from the numbers of the phase only (Mitmachbox::EvaluationAiMaterial),
# with the number check of Mitmachbox::EvaluationAiRequest.
#
#   Mitmachbox::EvaluationAiSummary.new(projekt_phase, stats, themes: open_answer_themes).call
#   # => [{ "heading" => "Beteiligung", "body" => "...", "unverified" => true }]   ("unverified" only when set)
#   # => []  for empty material, without a model call
#   # => nil when the request fails or yields nothing usable: the caller keeps what it had
#
# themes (optional) are the free-text themes of the same run; only their titles
# and counts reach the model (see Mitmachbox::EvaluationAiMaterial).
class Mitmachbox::EvaluationAiSummary
  FEATURE = "mitmachbox.phase_short_summary".freeze
  MAX_SECTIONS = 4
  PROMPT = "Schreibe die Kurzzusammenfassung dieser Phase aus dem Material.".freeze

  def initialize(projekt_phase, stats, themes: nil)
    @projekt_phase = projekt_phase
    @material = Mitmachbox::EvaluationAiMaterial.new(stats, projekt_phase: projekt_phase, themes: themes)
  end

  def call
    return [] if @material.empty?

    result = request.call(PROMPT) { |answer| texts(answer) }
    return if result.nil?

    sections = sections_of(result[:answer], result[:unverified])
    sections.presence
  end

  private

    def request
      Mitmachbox::EvaluationAiRequest.new(
        material: @material, feature: FEATURE, instructions: instructions, projekt: @projekt_phase.projekt, schema: schema
      )
    end

    def instructions
      <<~TEXT
        Du fasst eine Phase mit Mitmachbox-Befragung in einem Beteiligungsprojekt für die Verwaltung zusammen.
        Sprache der Texte (output language): #{::Ai::OutputLanguage.name_for(I18n.locale)}.

        Schreibe 3 bis #{MAX_SECTIONS} Abschnitte, zusammen 7 bis 10 Sätze. Jeder Abschnitt hat:
        - heading: eine kurze Zwischenüberschrift mit 2 bis 5 Wörtern
        - body: 2 bis 3 Sätze Fließtext. Kein HTML, kein Markdown, keine Aufzählung.

        Die Abschnitte decken ab: worum es in der Phase ging und ob sie noch läuft, wie viele Personen über welche Wege und an welchen Orten teilgenommen haben, die wichtigsten Ergebnisse der Fragen, Auffälligkeiten zwischen Orten oder Gruppen und im Vergleich zu früheren Runden, soweit das Material sie enthält. Jeder Satz bringt etwas Neues, nichts wiederholen.
      TEXT
    end

    def schema
      {
        type: "object",
        additionalProperties: false,
        properties: {
          sections: {
            type: "array",
            items: {
              type: "object",
              additionalProperties: false,
              properties: {
                heading: { type: "string", description: "Zwischenüberschrift mit 2 bis 5 Wörtern" },
                body: { type: "string", description: "2 bis 3 Sätze Fließtext" }
              },
              required: %w[heading body]
            }
          }
        },
        required: %w[sections]
      }
    end

    def items(answer)
      answer["sections"].is_a?(Array) ? answer["sections"] : []
    end

    # The texts the number check reads, by the position the model gave them.
    def texts(answer)
      items(answer).each_with_index.flat_map do |item, index|
        item.is_a?(Hash) ? [["#{index}.heading", item["heading"]], ["#{index}.body", item["body"]]] : []
      end.to_h
    end

    def sections_of(answer, unverified)
      items(answer).each_with_index.filter_map { |item, index| section(item, index, unverified) }.first(MAX_SECTIONS)
    end

    def section(item, index, unverified)
      return unless item.is_a?(Hash)

      body = item["body"].to_s.strip
      return if body.blank?

      { "heading" => item["heading"].to_s.strip, "body" => body }
        .tap { |section| section["unverified"] = true if (unverified & ["#{index}.heading", "#{index}.body"]).any? }
    end
end
