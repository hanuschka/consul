# frozen_string_literal: true

# One question of a Kurzumfrage in the new design (Tobias, 08.12.2026,
# galerie/kurzumfrage): a sheet with where the citizen stands ("Frage 2 von 4"), the
# answers as rows over the full width, the share of each answer as a bar in its row once
# the citizen has answered, back and next at the foot. Also used for the questions of a
# livestream.
#
#   render ProjektQuestions::SheetComponent.new(projekt_question, projekt_question_answer: answer)
class ProjektQuestions::SheetComponent < ApplicationComponent
  attr_reader :projekt_question, :projekt, :projekt_phase, :projekt_question_answer, :comment_tree
  delegate :current_user, to: :helpers

  def initialize(projekt_question, projekt_question_answer:)
    @projekt_question = projekt_question
    @projekt_question_answer = projekt_question_answer
    @projekt_phase = projekt_question.projekt_phase
    @projekt = projekt_phase.projekt
  end

  def before_render
    comment_variables = helpers.set_comments_view_context_variables(projekt_question, comment_order: "newest")

    @comment_tree = comment_variables[:comment_tree]
  end

  private

    def options
      @options ||= projekt_question.question_options.to_a
    end

    def question_ids
      @question_ids ||= projekt_question.base_query_for_navigation.ids
    end

    def number
      question_ids.index(projekt_question.id).to_i + 1
    end

    def total
      question_ids.size
    end

    def step?
      total > 1
    end

    def progress
      (number * 100.0 / total).round
    end

    def list?
      projekt_phase.question_list_enabled?
    end

    def problem
      @problem ||= projekt_question.permission_problem(current_user)
    end

    def answered?
      projekt_question_answer.persisted?
    end

    def chosen?(option)
      projekt_question_answer.projekt_question_option_id == option.id
    end

    # What the backend promises for "Antwortanzahl anzeigen": the distribution shows after
    # the own answer. Once the phase is over nobody can answer any more, so everybody sees it.
    def results?
      projekt_question.show_answers_count? && (answered? || projekt_phase.expired?)
    end

    def votes
      @votes ||= options.sum(&:answers_count)
    end

    def share(option)
      return 0 if votes.zero?

      (option.answers_count * 100.0 / votes).round
    end

    def hint
      if problem.blank? && projekt_phase.end_date.present?
        t("custom.projekts.projekt_questions.one_answer_until", date: l(projekt_phase.end_date, format: :date_only))
      else
        t("custom.projekts.projekt_questions.one_answer")
      end
    end

    def gate_text
      helpers.cannot_answer_projekt_question_callout_text(problem, projekt_phase)
    end

    def form_path
      if answered?
        projekt_projekt_question_answer_path(projekt, projekt_question_answer)
      else
        projekt_projekt_question_answers_path(projekt)
      end
    end

    def question_path(id)
      projekt_projekt_question_path(projekt, id, format: :js)
    end

    def list_path
      projekt_projekt_questions_path(projekt, current_projekt_question_id: projekt_question.id,
                                              projekt_phase_id: projekt_phase.id, format: :js)
    end

    def title_id
      "projekt_question_#{projekt_question.id}_title"
    end

    def comments?
      projekt_question.comments_enabled? && comment_tree.present?
    end
end
