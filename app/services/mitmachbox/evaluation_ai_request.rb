# One checked request to the Consul AI for a Mitmachbox phase: the material
# (numbers only, see Mitmachbox::EvaluationAiMaterial), one answer, the number
# check of every text the caller names, at most one repair round in the same
# chat. The pattern of Press::TextDraft.
#
#   request = Mitmachbox::EvaluationAiRequest.new(material: material, feature: "mitmachbox.phase_key_findings",
#                                                 instructions: INSTRUCTIONS, projekt: projekt, schema: SCHEMA)
#   request.call("Schreibe die Erkenntnisse.") { |answer| { "findings.0.body" => answer["findings"][0]["body"] } }
#   # => { answer: { ... }, unverified: ["findings.0.body"] } or nil
#
# The block maps the parsed answer to { path => text }; a path is unverified
# when its text holds a number the material does not back (tags are stripped
# first). What is still unbacked after the repair round is kept and flagged,
# the caller decides how to show it.
#
# An AI failure never raises: the answer is nil and the log line names the
# error class only, never the message, because a provider error can echo the
# prompt.
class Mitmachbox::EvaluationAiRequest
  REQUEST_TIMEOUT = 120
  REPAIR_NUMBERS = ::Press::TextDraft::REPAIR_NUMBERS

  RULES = <<~TEXT.freeze
    Du bekommst ausschließlich zusammengefasste Zahlen aus einer Befragung (keine Einzelantworten, keine Freitexte).

    Regeln:
    - Verwende nur Zahlen, die im Material stehen oder sich direkt daraus ergeben (Anteile aus Zählungen). Andere Zahlen sind verboten, auch geschätzte. Erfinde nichts, runde Prozente auf ganze Zahlen.
    - Nenne zu jedem Anteil die Basis („98 von 122“), wo es hilft.
    - Prozentwerte beziehen sich auf die Personen, die die Frage beantwortet haben.
    - Bei Mehrfachauswahl ergeben die Anteile zusammen mehr als 100 %.
    - Gruppen unter 10 Personen sind Tendenzen, keine belastbaren Anteile: sag das.
    - Läuft die Befragung noch (stand: laufend), ist es ein Zwischenstand.
    - Suche Auffälligkeiten in den Kreuztabellen (Unterschiede zwischen Orten oder Gruppen) und benenne Stärken wie Handlungsfelder ausgewogen.
    - Gibt es einen Vergleich mit früheren Runden (vergleich), beschreibe Veränderungen nur mit den Werten daraus. Eine Veränderung unter 5 Prozentpunkten oder mit weniger als 10 Antworten in einer der Runden ist höchstens eine Tendenz oder bleibt unerwähnt.
    - Keine Empfehlungen, die über die Daten hinausgehen.
    - Nenne nie eine Ursache für eine Veränderung oder einen Unterschied (kein „wegen“, „dank“, „aufgrund“).
    - Steht ein Hinweis zu anderen Orten oder einer anderen Laufzeit dabei, erwähne ihn, wenn du über diese Veränderung schreibst.
    - Fragen mit „demografisch: true“ beschreiben, wer teilgenommen hat (Alter, Geschlecht, Lebenssituation). Nutze sie als Merkmal für Unterschiede zwischen Gruppen, mit den Werten aus den Kreuztabellen; schließe von der Zusammensetzung nicht auf die ganze Bevölkerung.
    - Keine Quellenmarker wie „[1]“.
  TEXT

  # Only added when the material carries themes of the free texts.
  THEME_RULES = <<~TEXT.freeze
    - „freitext_themen“ nennt je offener Frage die Themen aus den eigenen Antworten (Titel und Anzahl) und wie viele Antworten ausgewertet wurden („ausgewertet“). Beschreibe sie nur mit diesen Titeln und Anzahlen. Zitiere keine Antworten und erfinde keine Inhalte zu einem Thema.
  TEXT

  class Unusable < StandardError; end

  def initialize(material:, feature:, instructions:, projekt:, schema:)
    @material = material
    @feature = feature
    @instructions = instructions
    @projekt = projekt
    @schema = schema
  end

  def call(prompt, &texts)
    chat = build_chat
    answer = ask(chat, "#{prompt}\n\nMaterial (JSON):\n#{JSON.pretty_generate(@material.to_h)}")
    unbacked = unbacked_by_path(texts.call(answer))
    repaired = repair(chat, unbacked, texts) if unbacked.any?
    answer, unbacked = repaired if repaired && repaired.last.size <= unbacked.size

    { answer: answer, unverified: unbacked.keys }
  rescue StandardError => e
    Rails.logger.warn("[Mitmachbox AI] #{@feature} failed: #{e.class}")
    nil
  end

  private

    def build_chat
      ::Ai::RubyLlmFactory
        .chat_with_json_output(@schema, feature: @feature, request_timeout: REQUEST_TIMEOUT)
        .with_instructions(::Ai::EvaluationContext.prepend_to("#{@instructions}\n\n#{rules}", @projekt))
    end

    def rules
      @material.to_h.key?("freitext_themen") ? "#{RULES}#{THEME_RULES}" : RULES
    end

    def ask(chat, prompt)
      answer = ::Ai::StructuredOutput.content_of(chat.ask(prompt))
      raise Unusable unless answer.is_a?(Hash)

      answer
    end

    # The same chat answers again, with the first answer in its history:
    # [answer, unbacked per path]. A failed repair is nil and leaves the first
    # answer, still flagged. A tie goes to the repaired answer.
    def repair(chat, unbacked, texts)
      answer = ask(chat, format(REPAIR_NUMBERS, numbers: unbacked.values.flatten.uniq.join(", ")))

      [answer, unbacked_by_path(texts.call(answer))]
    rescue StandardError => e
      Rails.logger.warn("[Mitmachbox AI] #{@feature} repair failed: #{e.class}")
      nil
    end

    # { path => numbers the material does not back } for the paths that have
    # any. Tags are stripped first.
    def unbacked_by_path(texts)
      texts.to_h { |path, text| [path, number_check.unbacked(ActionController::Base.helpers.strip_tags(text.to_s))] }
           .select { |_path, numbers| numbers.any? }
    end

    def number_check
      @number_check ||= ::Press::NumberCheck.new(@material.to_h)
    end
end
