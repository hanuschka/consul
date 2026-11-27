# Shared base of the controllers that place boxes in a Mitmachbox phase: the
# tab's assign/location/end forms and the box page with its time windows and
# Wi-Fi networks. They act only in a phase the manager may update, once its
# survey exists on the platform.
module Adm::Projekts::MitmachboxPhaseScoped
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  included do
    before_action :set_projekt_phase
    before_action :authorize_phase
    before_action :ensure_remote_survey
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
    end

    def authorize_phase
      authorize @projekt_phase, :update?, policy_class: Adm::Projekts::ProjektPhasePolicy
    end

    def ensure_remote_survey
      unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
        redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase)
      end
    end

    def deployments_tab_path
      mitmachbox_deployments_adm_projekts_phase_path(@projekt_phase)
    end

    # Projekt, phase and the tab "Boxen & Zeitplan".
    def phase_breadcrumbs
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_deployments.title"), url: deployments_tab_path }
      ]
    end

    # A time from the platform's API.
    def parse_time(iso)
      iso.present? ? Time.iso8601(iso) : nil
    end
end
