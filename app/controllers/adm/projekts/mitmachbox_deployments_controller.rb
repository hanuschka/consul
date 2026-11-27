class Adm::Projekts::MitmachboxDeploymentsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxErrorHandling

  before_action :set_projekt_phase
  before_action :authorize_phase
  before_action :ensure_remote_survey
  before_action :set_deployment, only: %i[edit update destroy]

  def new
    @assignments = selectable_assignments
    @deployment = { "assignment_id" => params[:assignment_id] }
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    assignment_id = params.require(:deployment)[:assignment_id]
    location = params.require(:deployment)[:location].presence
    now = Time.current

    mitmachbox_client.deployments.create(
      assignment_id: assignment_id,
      survey_id: @projekt_phase.mitmachbox_survey_id,
      location: location,
      replace_schedule: (true if params[:replace_schedule] == "1")
    )

    redirect_to deployments_tab_path, notice: created_notice(assignment_id, now)
  rescue Mitmachbox::ConflictError => e
    raise unless e.api_code == "schedule_replace_required"

    render_replace_confirmation(e, assignment_id, location)
  end

  def edit
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    mitmachbox_client.deployments.update(
      @deployment["id"],
      location: params.require(:deployment)[:location].presence
    )

    redirect_to deployments_tab_path, notice: t("adm.projekts.mitmachbox.deployments.updated")
  end

  def destroy
    mitmachbox_client.deployments.delete(@deployment["id"])

    redirect_to deployments_tab_path, notice: t("adm.projekts.mitmachbox.deployments.ended")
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

    # Authorization is per phase, but the deployments API is org-wide. Reject
    # any deployment that doesn't belong to this phase's survey so a manager
    # can't edit/end another projekt's deployment by guessing its id.
    def set_deployment
      @deployment = mitmachbox_client.deployments.find(params[:id])

      unless @deployment["survey_id"].to_s == @projekt_phase.mitmachbox_survey_id.to_s
        redirect_to deployments_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
      end
    end

    def mitmachbox_error_redirect_path
      deployments_tab_path
    end

    # The platform ends a schedule it would replace only after confirmation:
    # show what would end and offer to resend with replace_schedule.
    def render_replace_confirmation(error, assignment_id, location)
      @assignments = selectable_assignments
      @deployment = { "assignment_id" => assignment_id, "location" => location }
      @replaced_rows = replaced_rows(error.details&.dig("deployments") || [])
      @breadcrumbs = breadcrumbs_for_action(t("adm.projekts.mitmachbox_deployments.new.title"))
      render :new, status: :conflict
    end

    def replaced_rows(deployments)
      deployments.map do |deployment|
        starts_at = parse_time(deployment["starts_at"])
        windows = Array(deployment["windows"]).join(", ").presence || t("adm.projekts.mitmachbox.deployments.replace_all_day")
        planned = if starts_at && starts_at > Time.current
          t("adm.projekts.mitmachbox.deployments.replace_planned",
            date: starts_at.in_time_zone(Mitmachbox::NextSyncNote::BERLIN).strftime("%d.%m.%Y"))
        end

        [deployment["survey_title"], deployment["location"].presence, windows, planned].compact.join(" · ")
      end
    end

    # The assignment succeeded, so a box that cannot be read afterwards only
    # drops the note. The deployment starts now (as in the platform's dialog).
    def created_notice(assignment_id, now)
      [t("adm.projekts.mitmachbox.deployments.created"), next_sync_note(assignment_id, now)].compact.join(" ")
    end

    def next_sync_note(assignment_id, now)
      device = mitmachbox_client.assignments.find(assignment_id)["device"]
      return if device.nil? || device["normal_sync_seconds"].nil?

      Mitmachbox::NextSyncNote.text(next_sync_by: device["next_sync_by"], normal_seconds: device["normal_sync_seconds"],
                                    starts_at: now, now: now)
    rescue Mitmachbox::Error
      nil
    end

    def parse_time(iso)
      iso.present? ? Time.iso8601(iso) : nil
    end

    def selectable_assignments
      mitmachbox_fetch_all { |page, per_page| mitmachbox_client.assignments.list(page: page, per_page: per_page) }
        .reject { |assignment| assignment["status"] == "ended" }
    end

    def deployments_tab_path
      mitmachbox_deployments_adm_projekts_phase_path(@projekt_phase)
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_deployments.title"), url: deployments_tab_path },
        { name: action_title }
      ]
    end
end
