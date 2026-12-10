# The tone of a Mitmachbox phase's free texts with the Consul AI (CON-3434): one
# call per phase, two German words like `tone_of_participation` of the other
# phases. Like Mitmachbox::OpenAnswerThemes it sends citizens' words, so:
#
# - The caller gates (phase switch, AI available). Every text arrives already
#   scrubbed (Mitmachbox::OpenAnswerTexts).
# - At most MAX_TEXTS texts go out (the questions in turn, so a long list does
#   not crowd out the others), each cut to TEXT_CUT characters, one per line:
#   no id, question, source, place, date or device.
# - Fewer than MIN_TEXTS texts in all: nil, no call.
# - The answer is the model's own wording and is scrubbed again. A final full
#   stop is dropped and commas, semicolons and slashes become spaces. It counts
#   only as 1 to 3 words of letters or hyphens, at most MAX_LENGTH characters; a
#   figure, a removal marker, a sentence or anything longer is nil.
#
#   Mitmachbox::OpenAnswerTone.new(projekt_phase, Mitmachbox::OpenAnswerTexts.new(...).call).call
#   # => "kritisch konstruktiv", or nil
#
# A failed call is logged with the error class only: a provider error can echo
# the prompt, which holds citizens' texts.
class Mitmachbox::OpenAnswerTone
  FEATURE = "mitmachbox.open_answer_tone".freeze
  MIN_TEXTS = 10
  MAX_TEXTS = 200
  TEXT_CUT = 200
  MAX_LENGTH = 40
  MAX_WORDS = 3
  WORD = /\p{L}+(?:-\p{L}+)*/
  ANSWER = /\A#{WORD}(?: #{WORD}){0,#{MAX_WORDS - 1}}\z/

  INSTRUCTIONS = <<~TEXT.freeze
    Du wertest eigene Antworten (Freitexte) aus einer Bürgerbeteiligung einer
    Kommune aus. Du bekommst eine Liste von Texten, einen pro Zeile.

    Bestimme die Tonalität aller Texte zusammen und nenne sie in genau zwei
    deutschen Wörtern. Nimm breite, beschreibende Begriffe (zum Beispiel
    „positiv unterstützend“, „kritisch besorgt“, „neutral sachlich“); du darfst
    eigene Begriffe bilden. Erkläre deine Wahl nicht und schreibe nichts
    weiter: antworte nur mit den zwei Wörtern, ohne Zahlen, Namen und Zitate.
    „[entfernt]“ steht für entfernte Namen oder Kontaktdaten. Errate nichts.
  TEXT

  def initialize(projekt_phase, questions)
    @projekt_phase = projekt_phase
    @questions = questions
  end

  def call
    texts = sample
    return if texts.size < MIN_TEXTS

    accepted(ask(texts))
  rescue StandardError => e
    Rails.logger.warn("[Mitmachbox AI] #{FEATURE} failed: #{e.class.name}")
    nil
  end

  private

    # The texts of all questions in turn, cut, at most MAX_TEXTS.
    def sample
      lists = @questions.map { |question| question[:texts].pluck(:text) }
      longest = lists.map(&:size).max.to_i

      Array.new(longest) { |index| lists.filter_map { |list| list[index] } }
           .flatten
           .map { |text| text.to_s.squish[0, TEXT_CUT] }
           .compact_blank
           .first(MAX_TEXTS)
    end

    def ask(texts)
      chat = ::Ai::RubyLlmFactory
             .chat_for(::Ai::ModelProfile.default, feature: FEATURE,
                                                   request_timeout: Mitmachbox::EvaluationAiRequest::REQUEST_TIMEOUT)
             .with_instructions(::Ai::EvaluationContext.prepend_to(INSTRUCTIONS, @projekt_phase.projekt))
      chat.ask("Texte:\n#{texts.join("\n")}").content.to_s
    end

    # The scrubbed answer when it is one to three plain words, otherwise nil. A
    # model's usual wording ("kritisch.", "Kritisch, konstruktiv") is brought
    # to plain words first: no final full stop, commas, semicolons and slashes
    # as spaces.
    def accepted(answer)
      text = Mitmachbox::OpenAnswerScrubber.scrub(answer.to_s).text
                                           .sub(/[.!?]+\s*\z/, "")
                                           .tr(",;/", "   ")
                                           .squish
      text if text.length <= MAX_LENGTH && text.match?(ANSWER)
    end
end
