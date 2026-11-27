# Shared base of the controllers that work on one box (a loan, "assignment" on
# the platform) inside a Mitmachbox phase: the box page and the forms for its
# time windows and Wi-Fi networks.
#
# Authorization is per phase, but the platform API is org-wide. The box id
# from the URL is therefore resolved through the platform (which only knows
# the organization's own loans) and only loans the tab "Boxen & Zeitplan"
# would list (not ended) open at all.
#
# The including controller adds `before_action :load_box` (and
# `load_wifi_networks` where it needs the networks); the box page calls them
# itself, so it can render an API error inline.
module Adm::Projekts::MitmachboxBoxScoped
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  included do
    before_action :set_projekt_phase
    before_action :authorize_phase
    before_action :ensure_remote_survey
    helper_method :box_capable?, :schedule_editable?, :wifi_editable?, :wifi_gate_reason, :deployments_tab_path, :box_path, :box_param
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

    # Sets @assignment, @deployments (the box's servable deployments of every
    # survey, the running one first, then by start) and @own_deployments (the
    # ones of this phase's survey). Redirects to the tab when the platform
    # does not know the box or its loan has ended.
    def load_box
      @assignment = mitmachbox_client.assignments.find(box_param)
      return redirect_to_tab_not_found if @assignment["status"] == "ended"

      @deployments = servable_deployments.sort_by do |deployment|
        [deployment["status"] == "active" ? 0 : 1, deployment["starts_at"]]
      end
      @own_deployments = @deployments.select do |deployment|
        deployment["survey_id"].to_s == @projekt_phase.mitmachbox_survey_id.to_s
      end
    rescue Mitmachbox::NotFoundError
      redirect_to_tab_not_found
    end

    # Sets @wifi_networks, in the order the box tries them.
    def load_wifi_networks
      networks = mitmachbox_client.wifi_networks.list(@assignment["id"])["data"]
      @wifi_networks = networks.sort_by { |network| network["position"].to_i }
    end

    def servable_deployments
      mitmachbox_fetch_all do |page, per_page|
        mitmachbox_client.deployments.list(assignment_id: @assignment["id"], page: page, per_page: per_page)
      end.reject { |deployment| deployment["status"] == "ended" }
    end

    # The box's own capabilities, from its last sync. Old firmware reports none.
    def box_capable?(capability)
      Array(@assignment.dig("device", "capabilities")).include?(capability)
    end

    # Time windows: a box that plays schedules, while its loan has not ended.
    def schedule_editable?
      box_capable?("schedule") && @assignment["status"] != "ended"
    end

    # Wi-Fi networks belong to the loan, not to a project. They are editable
    # in the phase whose survey the box shows right now (so a manager cannot
    # change a box that runs another project), and only during the loan.
    def wifi_editable?
      box_capable?("wifi") && @assignment["status"] == "active" && @own_deployments.any?
    end

    # Why Wi-Fi networks cannot be changed: the first reason that applies (the
    # key under adm.projekts.mitmachbox.boxes.wifi), nil when they can.
    def wifi_gate_reason
      return if wifi_editable?

      if !box_capable?("wifi") then "needs_firmware"
      elsif @assignment["status"] != "active" then "not_active"
      else "other_phase"
      end
    end

    # The box id in the URL: the member id on the box page, the parent id on
    # the nested resources of the window and Wi-Fi forms.
    def box_param
      params[:mitmachbox_box_id] || params[:id]
    end

    def deployments_tab_path
      mitmachbox_deployments_adm_projekts_phase_path(@projekt_phase)
    end

    def box_path
      adm_projekts_phase_mitmachbox_box_path(@projekt_phase, box_param)
    end

    def redirect_to_tab_not_found
      redirect_to deployments_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
    end

    # Errors of a write return to the box page, whose GET renders them inline.
    # (The tab's GET does too, so neither can loop.)
    def mitmachbox_error_redirect_path
      box_param.present? ? box_path : deployments_tab_path
    end
end
