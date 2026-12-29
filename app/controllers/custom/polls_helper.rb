load Rails.root.join("app", "helpers", "polls_helper.rb")

module PollsHelper
  def poll_answers_by_question_for_current_user(poll)
    @poll_answers_by_question_for_current_user ||= {}
    @poll_answers_by_question_for_current_user[poll.id] ||=
      if current_user
        Poll::Answer.by_question(poll.questions.select(:id)).by_author(current_user).group_by(&:question_id)
      else
        {}
      end
  end

  def poll_participant_order_seed
    session[:guest_user_id].presence ||
      current_user&.id ||
      (session[:poll_order_seed] ||= SecureRandom.hex(8))
  end

  def any_answer_with_image?(question)
    question.question_answers.any? { |answer| answer.images.any? }
  end

  def answer_with_description?(answer)
    answer.description.present? || answer.more_info_iframe.present? || answer.images.any? || answer.documents.present? || answer.videos.present?
  end

  def can_answer_be_open?(question)
    question.question_answers.pluck(:open_answer).count(true) < 1
  end

  def link_to_poll(text, poll, class_name: "")
    if can?(:results, poll) && poll.expired?
      link_to text, results_poll_path(poll.id), class: class_name, data: { turbolinks: false }
    elsif can?(:stats, poll) && poll.expired?
      link_to text, stats_poll_path(poll.id), class: class_name, data: { turbolinks: false }
    else
      link_to text, poll_path(poll.id), class: class_name, data: { turbolinks: false }
    end
  end

  def link_to_poll_with_block(poll, &block)
    if can?(:results, poll)
      link_to(results_poll_path(poll.id), data: { turbolinks: false }, &block)
    elsif can?(:stats, poll)
      link_to(stats_poll_path(poll.id), data: { turbolinks: false }, &block)
    else
      link_to(poll_path(poll.id), data: { turbolinks: false }, &block)
    end
  end

  # def poll_remaining_activity_days(poll)
  #   remaining_days = (poll.ends_at.to_date - Date.today).to_i

  #   if remaining_days > 0
  #     t("custom.polls.poll.days_left", count: (poll.ends_at.to_date - Date.today).to_i )
  #   elsif remaining_days == 0
  #     t("custom.polls.poll.expires_today")
  #   else
  #     t("custom.polls.poll.expired")
  #   end
  # end

  def cannot_answer_callout_text(permission_problem_key, voting_phase)
    return nil if permission_problem_key.blank?

    message = sanitize(t("custom.projekt_phases.permission_problem.poll_votes.#{permission_problem_key}",
             sign_in: link_to_signin(projekt_phase: voting_phase), sign_up: link_to_signup,
             guest_sign_in: link_to_guest_signin,
             enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: voting_phase),
             verify: link_to_verify_account,
             city: Setting["org_name"],
             geozones: voting_phase.geozone_restrictions_formatted,
             age_restriction: voting_phase.age_restriction_formatted,
             restricted_streets: voting_phase.street_restrictions_formatted,
             individual_group_values: voting_phase.individual_group_value_restriction_formatted
            ))
    return message unless permission_problem_key.in?(%i[not_logged_in guest_not_logged_in])

    safe_join([message, link_to_sms_signin(projekt_phase: voting_phase)].compact, " ")
  end

  def cannot_answer_callout_class(permission_problem_key)
    return "primary" if permission_problem_key.in?([:not_logged_in, :guest_not_logged_in])

    "warning"
  end
end
