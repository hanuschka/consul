class Shared::NewButtonComponent < ApplicationComponent
  delegate :can?, :current_user,
           :sanitize,
           :link_to_signin, :link_to_signup, :link_to_verify_account,
           :link_to_guest_signin, :link_to_sms_signin, :link_to_enter_missing_user_data, to: :helpers

  def initialize(projekt_phase: nil, resources_name: nil, query_params: nil)
    @projekt_phase = projekt_phase
    @resources_name = resources_name
    @query_params = query_params
  end

  def render?
    return true if current_user&.guest?

    return false if @projekt_phase&.selectable_by_admins_only? && !current_user&.has_pm_permission_to?("manage", @projekt_phase.projekt)
    return true if current_user.blank?
    return true if @projekt_phase&.projekt&.overview_page? # projects overview page

    return false if @projekt_phase.blank?

    if @projekt_phase.is_a?(ProjektPhase::BudgetPhase) # projekt page footer tab for budgets
      can? :create, Budget::Investment.new(budget: @projekt_phase.budget)
    else
      true # all other pages including footer tabs
    end
  end

  private

    def permission_problem_key
      if @projekt_phase.present?
        @permission_problem_key ||= @projekt_phase.permission_problem(current_user, location: :new_button_component)
      end
    end

    # Staff may always create. In the user view of the admin topbar the button
    # answers with the note a citizen gets.
    def user_view_permission_problem_key
      if @projekt_phase.present? && permission_problem_key.blank?
        @user_view_permission_problem_key ||=
          helpers.user_view_permission_problem(@projekt_phase, location: :new_button_component)
      end
    end

    def note_permission_problem_key
      permission_problem_key.presence || user_view_permission_problem_key
    end

    def permission_problem_message(permission_problem_key)
      message = sanitize(
        t(path_to_key(permission_problem_key),
              sign_in: link_to_signin(intended_path: CGI::escape(link_path), projekt_phase: @projekt_phase),
              sign_up: link_to_signup(intended_path: CGI::escape(link_path)),
              guest_sign_in: link_to_guest_signin(intended_path: CGI::escape(link_path)),
              enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: @projekt_phase),
              verify: link_to_verify_account,
              city: Setting["org_name"],
              geozones: @projekt_phase&.geozone_restrictions_formatted,
              registered_address_groupings: @projekt_phase&.registered_address_grouping_restriction_formatted,
              age_restriction: @projekt_phase&.age_restriction_formatted,
              restricted_streets: @projekt_phase&.street_restrictions_formatted,
              individual_group_values: @projekt_phase&.individual_group_value_restriction_formatted,
              max_submissions: @projekt_phase&.max_submissions_per_user,
              max_pin_number: @projekt_phase.is_a?(ProjektPhase::PointOfInterestPhase) ? @projekt_phase.max_pins_per_user : nil
        )
      )
      return message unless permission_problem_key.in?(%i[not_logged_in guest_not_logged_in])

      safe_join([message, link_to_sms_signin(intended_path: CGI::escape(link_path),
                                             projekt_phase: @projekt_phase)].compact, " ")
    end

    # In the new design the soft note of the support button (mixins/note.scss), in the old
    # one the red box. The click on the button moves the focus here, hence the tabindex.
    def not_allowed_message_classes
      classes = %w[new-resource-not-allowed-message]
      classes.unshift("callout", "alert") if !Setting.new_design_enabled?

      if permission_problem_key.blank?
        classes << "js-studio-show-on-preview"
      end

      classes.join(" ")
    end

    def path_to_key(permission_problem_key)
      if @projekt_phase &&
          I18n.exists?("custom.projekt_phases.permission_problem.new_button_component.#{@projekt_phase.name}.#{permission_problem_key}")
        "custom.projekt_phases.permission_problem.new_button_component.#{@projekt_phase.name}.#{permission_problem_key}"
      else
        "custom.projekt_phases.permission_problem.new_button_component.shared.#{permission_problem_key}"
      end
    end

    def link_params_hash
      link_params = {}
      permitted_query_params = %i[order]

      if @projekt_phase.present?
        link_params[:projekt_phase_id] = @projekt_phase.id
        link_params[:projekt_id] = @projekt_phase.projekt.id
      end

      link_params[:origin] = "projekt" if controller_name == "pages"

      link_params.merge!(@query_params.permit(permitted_query_params).to_h) if @query_params.present?

      link_params
    end

    def new_button_classes
      classes = %w[button -orange expanded new-resource-button]

      if @projekt_phase.class.name.in?(["ProjektPhase::ProposalPhase", "ProjektPhase::DebatePhase"]) ||
          @resources_name.in?(["proposals", "debates"])
        classes << "js-preselect-projekt"
      end

      classes.join(" ")
    end

    def button_text
      if @projekt_phase.is_a?(ProjektPhase::BudgetPhase)
        @projekt_phase&.cta_button_name.presence || t("budgets.investments.index.sidebar.create")
      elsif @projekt_phase.is_a?(ProjektPhase::ProposalPhase) || @resources_name == "proposals"
        @projekt_phase&.cta_button_name.presence || t("proposals.index.start_proposal")
      elsif @projekt_phase.is_a?(ProjektPhase::DebatePhase) || @resources_name == "debates"
        @projekt_phase&.cta_button_name.presence || t("debates.index.start_debate")
      elsif @projekt_phase.is_a?(ProjektPhase::PointOfInterestPhase)
        @projekt_phase&.cta_button_name.presence || t("custom.projekt_point_of_interest_pins.index.add_pin")
      end
    end

    def link_path
      if @projekt_phase.is_a?(ProjektPhase::BudgetPhase)
        new_budget_investment_path(@projekt_phase.budget, projekt_phase_id: @projekt_phase,
projekt_id: @projekt)
      elsif @projekt_phase.is_a?(ProjektPhase::ProposalPhase) || @resources_name == "proposals"
        new_proposal_path(link_params_hash)
      elsif @projekt_phase.is_a?(ProjektPhase::DebatePhase) || @resources_name == "debates"
        new_debate_path(link_params_hash)
      elsif @projekt_phase.is_a?(ProjektPhase::PointOfInterestPhase)
        new_projekt_point_of_interest_pin_path(link_params_hash)
      end
    end

    def show_ai_flow_link?
      feature_key = ai_flow_feature_key
      return false if feature_key.blank?
      return false if !@projekt_phase.feature?(feature_key)

      if Ai::Settings.ai_available?
        true
      else
        current_user&.administrator? || current_user&.projekt_manager?
      end
    end

    def ai_flow_disabled?
      !Ai::Settings.ai_available?
    end

    def ai_flow_feature_key
      @projekt_phase.ai_flow_feature_key
    end

    def ai_flow_link_path
      if @projekt_phase.is_a?(ProjektPhase::BudgetPhase)
        generate_budget_investment_new_path(projekt_phase_id: @projekt_phase.id)
      else
        generate_proposal_new_path(projekt_phase_id: @projekt_phase.id)
      end
    end

    # In the new design the AI flow is the second way in: an outline below the button.
    def ai_flow_button_classes
      classes = %w[button expanded new-resource-button ai-flow-button]
      classes << "hollow" if Setting.new_design_enabled?

      classes.join(" ")
    end

    def ai_flow_button_label
      text = t("ai_proposal_flow.entry_button")

      return text if !Setting.new_design_enabled?

      safe_join([tag.i(class: "icon-sparkles", aria: { hidden: true }), text], " ")
    end

    def new_button_html
      link_to button_text, link_path, class: new_button_classes, data: { turbolinks: false }
    end
end
