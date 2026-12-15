module ProjektQuestionsHelper
  # The partial of a question ("projekt_question") or of the list of all questions
  # ("projekt_question_list") in the design of the instance.
  def projekt_question_partial(name)
    "custom/projekts/partials/#{name}#{"_new" if Setting.new_design_enabled?}"
  end

  def cannot_answer_projekt_question_callout_text(permission_problem_key, projekt_phase)
    return nil if permission_problem_key.blank?

    message = sanitize(t(
      "custom.projekt_phases.permission_problem.#{projekt_phase.resources_name}.#{permission_problem_key}",
      sign_in: link_to_signin(projekt_phase: projekt_phase), sign_up: link_to_signup,
      guest_sign_in: link_to_guest_signin,
      enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: projekt_phase),
      verify: link_to_verify_account,
      city: Setting["org_name"],
      geozones: projekt_phase.geozone_restrictions_formatted,
      age_restriction: projekt_phase.age_restriction_formatted,
      restricted_streets: projekt_phase.street_restrictions_formatted,
      individual_group_values: projekt_phase.individual_group_value_restriction_formatted
    ))
    return message unless permission_problem_key.in?(%i[not_logged_in guest_not_logged_in])

    safe_join([message, link_to_sms_signin(projekt_phase: projekt_phase)].compact, " ")
  end
end
