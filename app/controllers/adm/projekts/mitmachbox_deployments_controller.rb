class Adm::Projekts::MitmachboxDeploymentsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxPhaseScoped

  before_action :set_deployment, only: %i[edit update destroy]

  def new
    @assignments = selectable_assignments
    @deployment = { "assignment_id" => params[:assignment_id] }
    @running_elsewhere = running_elsewhere(params[:assignment_id])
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
    # show what would end and offer to resend with replace_schedule. The
    # confirmation does not depend on the list: without one it still asks.
    # A box that can no longer be assigned is not asked about.
    def render_replace_confirmation(error, assignment_id, location)
      @assignments = selectable_assignments
      unless @assignments.any? { |assignment| assignment["id"].to_s == assignment_id.to_s }
        return redirect_to deployments_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
      end

      @deployment = { "assignment_id" => assignment_id, "location" => location }
      @replace_required = true
      @replaced_rows = replaced_rows(replaced_deployments(error.details))
      @breadcrumbs = breadcrumbs_for_action(t("adm.projekts.mitmachbox_deployments.new.title"))
      render :new, status: :conflict
    end

    # details.deployments of the 409, as far as it is a list of hashes.
    def replaced_deployments(details)
      deployments = details.is_a?(Hash) ? details["deployments"] : nil
      deployments.is_a?(Array) ? deployments.grep(Hash) : []
    end

    def replaced_rows(deployments)
      deployments.map do |deployment|
        starts_at = parse_time(deployment["starts_at"])
        windows = Array(deployment["windows"]).join(", ").presence || t("adm.projekts.mitmachbox.deployments.replace_all_day")
        planned = if starts_at && starts_at > Time.current
          t("adm.projekts.mitmachbox.deployments.replace_planned",
            date: starts_at.in_time_zone(Mitmachbox::TIME_ZONE).strftime("%d.%m.%Y"))
        end

        [deployment["survey_title"], deployment["location"].presence, windows, planned].compact.join(" · ")
      end
    end

    # The assignment succeeded, so a box that cannot be read afterwards (or
    # reports an unreadable time) only drops the note. The deployment starts
    # now, or with a loan that begins later (as on the platform's survey page).
    def created_notice(assignment_id, now)
      [t("adm.projekts.mitmachbox.deployments.created"), next_sync_note(assignment_id, now)].compact.join(" ")
    end

    def next_sync_note(assignment_id, now)
      assignment = mitmachbox_client.assignments.find(assignment_id)
      device = assignment["device"]
      return if device.nil? || device["normal_sync_seconds"].nil?

      Mitmachbox::NextSyncNote.text(next_sync_by: device["next_sync_by"], normal_seconds: device["normal_sync_seconds"],
                                    starts_at: [now, parse_time(assignment["starts_at"])].compact.max, now: now)
    rescue Mitmachbox::Error, ArgumentError, TypeError
      nil
    end

    # The other surveys the box shows now: assigning ends them. nil while that
    # is unknown (no box chosen, or the platform cannot say): then a general
    # line warns instead.
    def running_elsewhere(assignment_id)
      return if assignment_id.blank?

      mitmachbox_fetch_all do |page, per_page|
        mitmachbox_client.deployments.list(assignment_id:, status: "active", page:, per_page:)
      end.reject { |deployment| deployment["survey_id"].to_s == @projekt_phase.mitmachbox_survey_id.to_s }
    rescue Mitmachbox::Error
      nil
    end

    def selectable_assignments
      mitmachbox_fetch_all { |page, per_page| mitmachbox_client.assignments.list(page: page, per_page: per_page) }
        .reject { |assignment| assignment["status"] == "ended" }
    end

    def breadcrumbs_for_action(action_title)
      phase_breadcrumbs + [{ name: action_title }]
    end
end
