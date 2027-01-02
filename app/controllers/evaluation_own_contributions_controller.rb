# "Was aus meinem Beitrag wurde": what became of the contributions of the person
# who is signed in. Whose contributions these are never comes from the address.
class EvaluationOwnContributionsController < ApplicationController
  include LandingPageResolvable
  include ProjektPreviewable

  skip_authorization_check

  before_action :set_projekt_phase
  before_action :authenticate_user!
  before_action :require_visible_projekt

  def show
    resolve_landing_page_for_projekt(@projekt)
    @own_contributions = ::EvaluationStatements::OwnContributions.new(@projekt_phase, current_user)

    # Personal: no cache may keep it, the browser's included.
    response.headers["Cache-Control"] = "no-store"
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:projekt_phase_id])
      @projekt = @projekt_phase.projekt

      not_found unless ::EvaluationStatements::OwnContributions.available?(@projekt_phase)
    end

    def require_visible_projekt
      not_found unless @projekt.visible_for?(current_user) || projekt_previewable?(@projekt)
    end

    def not_found
      raise ActiveRecord::RecordNotFound
    end
end
