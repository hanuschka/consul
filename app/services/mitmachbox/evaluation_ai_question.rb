# An administrator's question to the data of a Mitmachbox phase, answered by
# the Consul AI from the stored numbers only (Mitmachbox::EvaluationAiMaterial).
# The same stat question record and form as the other phase types
# (AiAnalytics::ProjektPhaseStatQuestion delegates here for a Mitmachbox phase).
#
#   Mitmachbox::EvaluationAiQuestion.new(stat_question).call
#   # status: processing -> completed, answer: escaped <p> paragraphs
#   #   (a last <p> with the flag text when a number stays unbacked)
#   # status: failed, answer: message  for empty material (no model call) or an AI failure
#
# The answer is plain model text, never trusted as HTML: every paragraph is
# escaped. An AI failure never raises and logs the error class only, because a
# provider error can echo the prompt.
class Mitmachbox::EvaluationAiQuestion
  FEATURE = "mitmachbox.phase_stat_question".freeze
  NOT_ANSWERABLE = "Dazu hat die Umfrage keine Daten.".freeze
  UNVERIFIED_KEY = "adm.projekts.projekts.evaluation.mitmachbox.ai.unverified".freeze

  def initialize(stat_question)
    @stat_question = stat_question
    @projekt_phase = stat_question.projekt_phase
  end

  def call
    return fail_with(no_data_message) if material.empty?

    @stat_question.update!(status: :processing)

    result = request.call(prompt) { |answer| { "answer" => answer["answer"] } }
    paragraphs = paragraphs_of(result && result[:answer]["answer"])
    return fail_with(error_message) if paragraphs.empty?

    @stat_question.update!(status: :completed, answer: html(paragraphs, result[:unverified].any?))
  rescue StandardError => e
    Rails.logger.warn("[Mitmachbox AI] #{FEATURE} failed: #{e.class}")
    fail_with(error_message)
  end

  private

    def material
      @material ||= Mitmachbox::EvaluationAiMaterial.new(stored_stats, projekt_phase: @projekt_phase, themes: stored_themes)
    end

    def stored_stats
      stored_data&.dig("stats")
    end

    # The themes stored on the row; the material takes their titles and counts
    # only, and only with the phase's switch on.
    def stored_themes
      stored_data&.dig("open_answer_themes")
    end

    def stored_data
      @projekt_phase.projekt_phase_evaluation&.data
    end

    def request
      Mitmachbox::EvaluationAiRequest.new(
        material: material, feature: FEATURE, instructions: instructions, projekt: @projekt_phase.projekt, schema: schema
      )
    end

    def prompt
      "Beantworte diese Frage der Verwaltung zur Phase:\nfrage: #{@stat_question.question}"
    end

    def instructions
      <<~TEXT
        Du beantwortest die Frage einer Verwaltungsmitarbeiterin oder eines Verwaltungsmitarbeiters zu den Ergebnissen einer Phase mit Mitmachbox-Befragung in einem Beteiligungsprojekt.
        Sprache der Antwort (output language): #{::Ai::OutputLanguage.name_for(I18n.locale)}.

        Antworte in 1 bis 3 kurzen Absätzen aus reinem Text, getrennt durch eine Leerzeile. Kein HTML, kein Markdown, keine Aufzählung.
        Steht die Antwort nicht im Material, antworte genau mit: #{NOT_ANSWERABLE}
      TEXT
    end

    def schema
      {
        type: "object",
        additionalProperties: false,
        properties: { answer: { type: "string", description: "Antwort in 1 bis 3 Absätzen aus reinem Text" } },
        required: %w[answer]
      }
    end

    def paragraphs_of(text)
      text.to_s.split(/\R{2,}/).map(&:strip).reject(&:blank?)
    end

    def html(paragraphs, unverified)
      paragraphs += [I18n.t(UNVERIFIED_KEY)] if unverified
      paragraphs.map { |paragraph| "<p>#{ERB::Util.html_escape(paragraph)}</p>" }.join("\n")
    end

    def fail_with(message)
      @stat_question.update!(status: :failed, answer: message)
    end

    def no_data_message
      I18n.t("custom.participation_stats.ai_question.mitmachbox_no_data")
    end

    def error_message
      I18n.t("custom.participation_stats.ai_question.error")
    end
end
