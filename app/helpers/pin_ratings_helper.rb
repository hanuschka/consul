module PinRatingsHelper
  PIN_RATING_TEXTS_SCOPE = "custom.projekt_phases.permission_problem.votes_component".freeze
  PIN_RATING_LABELS_SCOPE = "custom.projekt_phases.point_of_interest_phases.pins.rating".freeze

  # What the popup of a pin needs for its rating row, and what the rating
  # requests answer with. Nil when the phase does not offer ratings.
  def pin_rating_data(pin, user)
    phase = pin.projekt_phase
    return unless phase.ratings_enabled?

    problem = phase.rating_permission_problem(user)
    counts = pin.rating_counts
    mine = pin.rating_for(user)
    mine = nil if mine == "down" && phase.ratings_up_only?

    {
      url: rating_projekt_point_of_interest_pin_path(pin),
      up: counts[:up],
      down: counts[:down],
      mine: mine,
      up_only: phase.ratings_up_only?,
      can_rate: problem.blank?,
      reason_html: pin_rating_problem_html(problem, phase),
      labels: %w[up down failed].index_with { |key| t("#{PIN_RATING_LABELS_SCOPE}.#{key}") }
    }
  end

  def pin_rating_problem_html(problem, phase)
    return if problem.blank?

    message = sanitize(t(pin_rating_problem_key(problem, phase), **pin_rating_problem_params(phase)))
    return message unless problem.in?(%i[not_logged_in guest_not_logged_in])

    safe_join([message, link_to_sms_signin(projekt_phase: phase)].compact, " ")
  end

  private

    # The same placeholders as the texts of the support buttons.
    def pin_rating_problem_params(phase)
      {
        sign_in: link_to_signin(projekt_phase: phase),
        sign_up: link_to_signup,
        guest_sign_in: link_to_guest_signin,
        enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: phase),
        verify: link_to_verify_account,
        city: Setting["org_name"],
        geozones: phase.geozone_restrictions_formatted,
        registered_address_groupings: phase.registered_address_grouping_restriction_formatted,
        age_restriction: phase.age_restriction_formatted,
        restricted_streets: phase.street_restrictions_formatted,
        individual_group_values: phase.individual_group_value_restriction_formatted,
        max_supports: phase.try(:max_supports_per_user)
      }
    end

    def pin_rating_problem_key(problem, phase)
      specific = "#{PIN_RATING_TEXTS_SCOPE}.#{phase.name}.#{problem}"
      I18n.exists?(specific) ? specific : "#{PIN_RATING_TEXTS_SCOPE}.shared.#{problem}"
    end
end
