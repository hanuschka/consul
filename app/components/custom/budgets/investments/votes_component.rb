load Rails.root.join("app", "components", "budgets", "investments", "votes_component.rb")

class Budgets::Investments::VotesComponent < ApplicationComponent
  delegate :link_to_signin, :link_to_signup, :link_to_verify_account, :link_to_guest_signin,
           :link_to_sms_signin, :link_to_enter_missing_user_data,
           :projekt_feature?, :projekt_phase_feature?, to: :helpers

  private

    def cannot_vote_text
      # Nothing to explain on an investment the user has already supported: they can still
      # withdraw, and a limit notice next to the withdraw button reads as if they cannot.
      return if user_voted_for?

      if reason == :not_logged_in
        safe_join([sanitize(t(path_to_key, sign_in: link_to_signin, sign_up: link_to_signup)),
                   link_to_sms_signin(projekt_phase: investment.budget.projekt_phase)].compact, " ")

      elsif reason.present?
        text = t(
          path_to_key,
          sign_in: link_to_signin(projekt_phase: investment.budget.projekt_phase),
          sign_up: link_to_signup,
          guest_sign_in: link_to_guest_signin,
          enter_missing_user_data:
            link_to_enter_missing_user_data(projekt_phase: investment.budget.projekt_phase),
          verify: link_to_verify_account,
          city: Setting["org_name"],
          geozones: investment.budget.projekt_phase.geozone_restrictions_formatted,
          registered_address_groupings: investment.budget.projekt_phase.registered_address_grouping_restriction_formatted,
          age_restriction: investment.budget.projekt_phase.age_restriction_formatted,
          restricted_streets: investment.budget.projekt_phase.street_restrictions_formatted,
          max_supports: investment.budget.projekt_phase.max_supports_per_user,
          individual_group_values: investment.budget.projekt_phase.individual_group_value_restriction_formatted
        )
        return text unless reason == :guest_not_logged_in

        safe_join([sanitize(text),
                   link_to_sms_signin(projekt_phase: investment.budget.projekt_phase)].compact, " ")
      end
    end

    def path_to_key
      if I18n.exists?("custom.projekt_phases.permission_problem.votes_component.budget_phase.#{reason}")
        "custom.projekt_phases.permission_problem.votes_component.budget_phase.#{reason}"
      else
        "custom.projekt_phases.permission_problem.votes_component.shared.#{reason}"
      end
    end
end
