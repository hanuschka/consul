# Whoever may not open the form of a phase may not hand a contribution in either. The form is
# only one of the ways: a request can also come from a page that has been open for a while, from
# a stored draft or from the AI flow, so each of them asks again before it stores or publishes.
#
# The question always goes to the person who sends the request, never to the author: staff may
# hand in for somebody else.
module PhaseSubmissionGuard
  extend ActiveSupport::Concern

  private

    # The same question the action `new` of the contribution asks.
    def submission_refused?(projekt_phase)
      return false if projekt_phase.blank?
      return !projekt_phase.selectable_by?(current_user) if !projekt_phase.is_a?(::ProjektPhase::BudgetPhase)

      authorize! :create, ::Budget::Investment.new(budget: projekt_phase.budget)

      projekt_phase.permission_problem(current_user, location: :new_button_component).present?
    end

    # The phase an edited contribution would move to, if that phase does not admit the person.
    def refused_phase_change(resource, projekt_phase_id)
      return if projekt_phase_id.blank?
      return if projekt_phase_id.to_i == resource.projekt_phase_id_in_database

      projekt_phase = ::ProjektPhase.find_by(id: projekt_phase_id)

      projekt_phase if submission_refused?(projekt_phase)
    end

    # The page of the project gives the reason at its button, as it does for somebody who opens
    # the form. The reason itself stays out of the flash: it can list every street of an area,
    # too much for the session cookie.
    def respond_with_refused_submission(projekt_phase)
      flash[:alert] = t("custom.projekt_phases.permission_problem.submission_refused") if !request.get?

      url = page_path(projekt_phase.projekt.page.slug,
                      projekt_phase_id: projekt_phase.id,
                      anchor: "filter-subnav")

      respond_to do |format|
        format.html { redirect_to url }
        format.json { render json: { status: "failed", redirect_url: url } }
      end
    end
end
