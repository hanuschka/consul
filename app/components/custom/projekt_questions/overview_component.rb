# frozen_string_literal: true

# All questions of a Kurzumfrage in the new design (Tobias, 08.12.2026,
# galerie/kurzumfrage): one card, one row per question with its number, what it has
# collected and, for somebody who is signed in, whether it is answered.
#
#   render ProjektQuestions::OverviewComponent.new(projekt, projekt_questions)
class ProjektQuestions::OverviewComponent < ApplicationComponent
  attr_reader :projekt
  delegate :current_user, to: :helpers

  def initialize(projekt, projekt_questions)
    @projekt = projekt
    @projekt_questions = projekt_questions
  end

  private

    def questions
      @questions ||= @projekt_questions.sort_by(&:id)
    end

    def answered_ids
      return [] if current_user.blank?

      @answered_ids ||= ProjektQuestionAnswer.where(user: current_user, projekt_question_id: questions.map(&:id))
                                             .pluck(:projekt_question_id)
    end

    def answered?(question)
      answered_ids.include?(question.id)
    end

    def question_path(question)
      projekt_projekt_question_path(projekt, question.id, format: :js)
    end

    # Votes only where the question shows its numbers; open answers only where it has them.
    def facts(question)
      facts = []
      if question.show_answers_count?
        facts << t("custom.projekts.projekt_questions.votes", count: question.answers_count)
      end
      if question.comments_enabled?
        facts << t("custom.projekts.projekt_questions.open_answers", count: question.comments_count.to_i)
      end
      facts.join(" · ")
    end
end
