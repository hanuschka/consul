load Rails.root.join("app", "components", "polls", "questions", "answers_component.rb")

class Polls::Questions::AnswersComponent < ApplicationComponent
  delegate :projekt_feature?, :projekt_phase_feature?, :answer_with_description?, to: :helpers

  attr_reader :row

  def initialize(question, answer_updated: nil, open_answer_updated: nil, row: nil)
    @question = question
    @answer_updated = answer_updated
    @open_answer_updated = open_answer_updated
    @row = row
  end

  def question_answers
    question.answers_in_participant_order(question.question_answers, helpers.poll_participant_order_seed)
  end

  def poll_question_answers_class
    classes = ["poll-question-answers"]

    if question&.votation_type&.rating_scale?
      classes.push("rating-scale js-rating-scale")
    elsif show_additional_info_images?
      classes.push("regular")
      classes.push("regular-with-images")
      classes.push("-multi") if multiple_choice?
      classes.push("-pair") if image_answers_in_pairs?
    else
      classes.push("regular")
      classes.push("-multi") if multiple_choice?
      classes.push("answers-in-columns") if question&.show_answers_in_columns?
    end

    classes.join(" ")
  end

  def poll_answer_group_class
    classes = ["poll-answer-group"]

    if show_additional_info_images?
      classes.push("align-answers-top image-answers")
    end

    classes.join(" ")
  end

  def button_not_answered_class
    if question.votation_type&.rating_scale?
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

  def show_additional_info_images?
    return if question&.votation_type&.rating_scale?

    question.show_images?
  end

  # Pictures stand three in a row. Two or four of them stand as pairs, so that no row
  # is left with a single picture.
  def image_answers_in_pairs?
    [1, 2, 4].include?(question.question_answers.reject(&:open_answer).size)
  end

  def show_additional_info_description?(question_answer)
    return if question&.votation_type&.rating_scale?

    answer_with_description?(question_answer)
  end

  def multiple_choice?
    return question.max_votes > 1 if question.matrix_question?

    question.votation_type&.multiple? && question.max_votes.present?
  end

  def should_show_answer_weight?
    question&.votation_type&.multiple_with_weight? &&
      question.max_votes.present?
  end

  # Both read from Polls::AnswerAllowanceQuery, which is what the controller refuses
  # a write against: a button the page leaves enabled past the maximum is a tap that
  # is now rejected on arrival, and a selector offering more weight than is free is
  # a number the write would reduce anyway.
  #
  # This one also gained the per-answer cap the form component always applied and
  # this one never did — the two disagreed about max_votes_per_answer, and the
  # stricter of them is the one the write honours.
  def available_vote_weight(question_answer)
    return 0 if current_user.blank?

    ::Polls::AnswerAllowanceQuery.remaining_weight(
      question: question, user: current_user, title: question_answer.title,
      recorded_answers: user_answers
    )
  end

  def disable_answer?(question_answer)
    return false if current_user.blank?

    !::Polls::AnswerAllowanceQuery.call(
      question: question, user: current_user, title: question_answer.title,
      recorded_answers: user_answers, row: row
    )
  end

  def has_additional_info?(question_answer)
    question_answer.more_info_link.present? ||
      question_answer.more_info_iframe.present? ||
      show_additional_info_images? ||
      show_additional_info_description?(question_answer)
  end

  def new_design?
    Setting.new_design_enabled?
  end

  private

    def user_answers
      @user_answers ||= begin
        answers = helpers.poll_answers_by_question_for_current_user(question.poll)[question.id] || []
        row ? answers.select { |answer| answer.row_id == row.id } : answers
      end
    end
end
