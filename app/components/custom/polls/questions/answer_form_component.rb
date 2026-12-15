# frozen_string_literal: true

class Polls::Questions::AnswerFormComponent < ApplicationComponent
  attr_reader :question_answer, :user_answer, :question, :row
  delegate :can?, :current_user, :user_signed_in?, to: :helpers

  def initialize(question_answer:, user_answer: nil, row: nil)
    @question_answer = question_answer
    @user_answer = user_answer
    @question = question_answer.question
    @row = row
  end

  def already_answered?
    user_answer.present?
  end

  def should_show_answer_weight?
    question.votation_type&.multiple_with_weight? &&
      question.max_votes.present?
  end

  # How much of a weighted question's budget this option may still be given, from
  # Polls::AnswerAllowanceQuery — the same reading the controller refuses a write
  # against, so the selector cannot offer a number the write would then reject.
  def available_vote_weight
    return 0 if current_user.blank?

    if !question.votation_type&.multiple_with_weight?
      raise "available_vote_weight called for a non multiple_with_weight question"
    end

    ::Polls::AnswerAllowanceQuery.remaining_weight(
      question: question, user: current_user, title: question_answer.title,
      recorded_answers: user_answers
    )
  end

  # Only asked of an option not yet chosen — an answered one renders the other
  # branch — so it is the same question as "may one more of these be recorded".
  # The citizen's rows travel with it: asked without them, a question would count
  # the same rows once per button on the page.
  def disable_answer?
    return false if current_user.blank?

    !::Polls::AnswerAllowanceQuery.call(
      question: question, user: current_user, title: question_answer.title,
      recorded_answers: user_answers, row: row
    )
  end

  def button_not_answered_class
    if question&.votation_type&.rating_scale?
      "rating-scale-button"
    else
      "button secondary hollow expanded"
    end
  end

  def button_answered_class
    if question&.votation_type&.rating_scale?
      "rating-scale-button rating-scale-button--answered"
    else
      "button answered expanded"
    end
  end

  # The points one answer of a weighted question has. Up to five per answer they are
  # dots to tap (a tap on the highest one set takes them back); above that a minus and
  # a plus. Each button submits the form it stands in, with the new weight in `field`.
  def render_points(field:, current:, allowed:)
    title = question_answer.title
    control =
      if weight_cap <= 5
        tag.span(class: "dt-points--dots") do
          safe_join((1..weight_cap).map do |n|
            tag.button("", type: "submit", name: field, value: (n == current ? 0 : n),
                           class: (n <= current ? "dt-points--dot -on" : "dt-points--dot"),
                           disabled: n > allowed,
                           "aria-pressed": n <= current,
                           "aria-label": t("custom.polls.questions.points.dot", count: n, answer: title))
          end)
        end
      else
        tag.span(class: "dt-points--step") do
          safe_join([
            tag.button("−", type: "submit", name: field, value: current - 1, class: "dt-points--minus",
                            disabled: current.zero?,
                            "aria-label": t("custom.polls.questions.points.less", answer: title)),
            tag.span(current, class: "dt-points--value"),
            tag.button("+", type: "submit", name: field, value: current + 1, class: "dt-points--plus",
                            disabled: current + 1 > allowed,
                            "aria-label": t("custom.polls.questions.points.more", answer: title))
          ])
        end
      end

    tag.div(class: (current.positive? ? "dt-points -on" : "dt-points")) do
      safe_join([tag.span(title, class: "dt-points--label"), control])
    end
  end

  def weight_cap
    question.votation_type.max_votes_per_answer.presence || question.max_votes
  end

  private

    def user_answers
      @user_answers ||= helpers.poll_answers_by_question_for_current_user(question.poll)[question.id] || []
    end
end
