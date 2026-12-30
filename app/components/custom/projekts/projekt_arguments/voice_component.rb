# frozen_string_literal: true

# One voice of an argument phase in the new design (Tobias, 08.12.2026,
# galerie/stimmen-meinungen): a quote card. First what the person says, below it a small
# round picture, the name and the position, followed by the party where it is filled in.
# Without a picture the initials stand in the circle. A text longer than five lines is cut
# by the script and opens with "Weiterlesen" (custom/dt_voices.js); the whole text is always
# in the page.
#
#   render Projekts::ProjektArguments::VoiceComponent.new(voice: projekt_argument)
class Projekts::ProjektArguments::VoiceComponent < ApplicationComponent
  with_collection_parameter :voice

  # Quotation marks somebody typed around the text; the card sets its own.
  QUOTE_MARKS = /\A[\s"'„“”‚‘’»«]+|[\s"'„“”‚‘’»«]+\z/

  attr_reader :voice

  def initialize(voice:)
    @voice = voice
  end

  private

    def side
      voice.pro? ? "pro" : "con"
    end

    def text
      t("custom.projekts.projekt_arguments.quote", text: voice.note.to_s.gsub(QUOTE_MARKS, ""))
    end

    def text_id
      "dt-voice-text-#{voice.id}"
    end

    # "Verkehrsplaner der Stadt · Freie Wähler"
    def role
      [voice.position, voice.party].compact_blank.join(" · ")
    end

    def picture?
      voice.image.present? && voice.image.attached?
    end

    # The round picture is too small to carry the credit, so it stands below the person.
    def credits
      voice.image.credits if picture?
    end

    # The first letters of the first and the last name; titles such as "Dr." do not count.
    def initials
      words = voice.name.to_s.split.reject { |word| word.end_with?(".") }
      words = voice.name.to_s.split if words.empty?

      [words.first, (words.last if words.size > 1)].compact.map { |word| word[0] }.join.upcase
    end
end
