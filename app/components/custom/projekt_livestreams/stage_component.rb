# frozen_string_literal: true

# The stream of a livestream phase in the new design (Tobias, 09.12.2026,
# galerie/livestream-newsfeed): the video fills two thirds of the width, below it the title,
# the start written out and the description, cut after three lines. The question to the
# stream stands beside the video, so watching and answering go together; the other streams
# then follow as a row of cards below both. Without a question the list of streams takes
# the place beside the video. One stream alone, without a question, stands in the middle.
# The list shows only where the phase offers several streams.
#
# A question can come in while the stream runs (custom/projekt_livestreams/new_questions):
# its hint and the question itself always have their place, empty until then.
#
#   render ProjektLivestreams::StageComponent.new(livestream: projekt_livestream)
class ProjektLivestreams::StageComponent < ApplicationComponent
  attr_reader :livestream
  delegate :current_user, to: :helpers

  def initialize(livestream:)
    @livestream = livestream
  end

  private

    def streams
      @streams ||= livestream.projekt_phase.projekt_livestreams.select(:id, :title, :starts_at).to_a
    end

    def list?
      streams.size > 1
    end

    def question
      return @question if defined?(@question)

      @question = livestream.projekt_questions.first
    end

    def answer
      question.answer_for_user(current_user) || ProjektQuestionAnswer.new
    end

    def classes
      ["dt-livestream", "js-dt-livestream", ("-question" if question), ("-list" if list?)].compact.join(" ")
    end

    # Asked every ten seconds for new questions and new open answers
    # (custom/components/projekt_livestreams/livestream_livequestions.js).
    def live_url
      new_questions_projekt_livestream_path(livestream.id,
                                            current_projekt_question_id: question,
                                            most_recent_question_id: livestream.projekt_questions.last&.id)
    end

    def title(stream = livestream)
      stream.title.presence || t("custom.projekts.projekt_livestreams.untitled")
    end

    # "Dienstag, 8. Dezember 2026, 20:38 Uhr"
    def date(stream = livestream)
      l(stream.starts_at, format: t("custom.projekts.projekt_livestreams.date_format"))
    end

    def description
      WYSIWYGSanitizer.new.sanitize(livestream.description)
    end

    def text_id
      "dt-livestream-text-#{livestream.id}"
    end

    def list_title_id
      "dt-livestream-list-#{livestream.id}"
    end

    def current?(stream)
      stream.id == livestream.id
    end
end
