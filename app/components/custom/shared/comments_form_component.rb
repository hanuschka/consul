class Shared::CommentsFormComponent < ApplicationComponent
  attr_reader :record
  delegate :user_signed_in?, :link_to_signin, :link_to_signup, :link_to_guest_signin, :link_to_sms_signin,
           :link_to_enter_missing_user_data, :link_to_verify_account, :current_user, :can?, to: :helpers

  def initialize(record)
    @record = record
  end

  private

    def render?
      return true if user_signed_in? && (current_user.administrator? || current_user.has_pm_permission_to?(:manage, @projekt))
      return true unless record.class.name.in? %w[Proposal Budget::Investment Poll]

      helpers.projekt_phase_feature?(record.projekt_phase, "resource.show_comments")
    end

    def sheet?
      helpers.comment_sheet?(record)
    end

    # Nothing went wrong for a visitor who is not signed in: they get an invitation
    # instead of a warning.
    def gate?
      return permission_problem_key == :not_logged_in if projekt_phase.present?

      # A module without phases (ideas, reports, topics): signing in is all it takes.
      !user_signed_in? && record.try(:comments_allowed?, nil).present?
    end

    def return_path
      CGI.escape(helpers.commentable_page_path(record))
    end

    def sign_in_path
      helpers.new_user_session_path(intended_path: return_path)
    end

    def sign_up_path
      helpers.new_user_registration_path(intended_path: return_path)
    end

    def sms_hint
      link_to_sms_signin(projekt_phase: projekt_phase, intended_path: return_path)
    end

    def projekt_phase
      return nil if record.is_a?(Projekt)
      return record if record.is_a?(ProjektPhase)
      return record.projekt_phase if record.respond_to?(:projekt_phase)

      nil
    end

    def permission_problem_key
      return nil if projekt_phase.blank?

      @permission_problem_key ||= projekt_phase.permission_problem(current_user) || record_permission_problem_key
    end

    def record_permission_problem_key
      return if current_user&.administrator? || current_user&.projekt_manager?

      :investment_unfeasible if record.is_a?(Budget::Investment) && record.unfeasible? && record.valuation_finished?
    end

    def cannot_vote_text
      return nil if permission_problem_key.blank?

      message = sanitize(t(path_to_key,
               sign_in: link_to_signin(projekt_phase: projekt_phase), sign_up: link_to_signup,
               guest_sign_in: link_to_guest_signin,
               enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: projekt_phase),
               verify: link_to_verify_account,
               city: Setting["org_name"],
               geozones: projekt_phase.geozone_restrictions_formatted,
               registered_address_groupings: projekt_phase.registered_address_grouping_restriction_formatted,
               age_restriction: projekt_phase.age_restriction_formatted,
               restricted_streets: projekt_phase.street_restrictions_formatted,
               individual_group_values: projekt_phase.individual_group_value_restriction_formatted
      ))
      return message unless permission_problem_key.in?(%i[not_logged_in guest_not_logged_in])

      safe_join([message, link_to_sms_signin(projekt_phase: projekt_phase)].compact, " ")
    end

    def path_to_key
      if record.respond_to?(:projekt_phase) &&
        I18n.exists?("custom.projekt_phases.permission_problem.commenting.#{record.projekt_phase.name}.#{permission_problem_key}")
        "custom.projekt_phases.permission_problem.commenting.#{record.projekt_phase.name}.#{permission_problem_key}"
      else
        "custom.projekt_phases.permission_problem.commenting.shared.#{permission_problem_key}"
      end
    end

    def exception_for_investment?
      return true if record.is_a?(Budget::Investment) && record.unfeasible? && record.valuation_finished?
      return true if record.is_a?(Budget::Investment) && !record.budget.current_phase.kind.in?(%w[informing accepting reviewing])

      false
    end
end
