# Time windows of the phase's survey on one box: create, change and delete.
# Only deployments of this phase's survey are editable; the deployment comes
# from the box's own servable deployments, so a deployment or window id from
# the URL that belongs to another survey or box is "not found" before any
# write. The platform's own sentences (overlap, outside the period) re-render
# the form with the values kept; other errors return to the box page.
class Adm::Projekts::MitmachboxBoxWindowsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxBoxScoped

  before_action :load_box
  before_action :require_schedule_editable
  before_action :set_deployment
  before_action :set_window, only: %i[edit update destroy]

  def new
    @form = Mitmachbox::WindowForm.new
    @breadcrumbs = breadcrumbs_for_window(t(".title"))
  end

  def create
    @form = Mitmachbox::WindowForm.new(form_params)
    return render_form(:new) unless @form.valid?

    deployment = @deployment || own_deployment_at(@form.location)
    saved_deployment =
      if deployment
        mitmachbox_client.windows.create(deployment["id"], @form.to_api)
        deployment
      else
        mitmachbox_client.deployments.create(
          assignment_id: @assignment["id"], survey_id: @projekt_phase.mitmachbox_survey_id,
          location: @form.location.to_s.strip.presence, windows: [@form.to_api]
        )
      end

    redirect_to box_path, notice: saved_notice(t("adm.projekts.mitmachbox.boxes.window.created"), saved_deployment)
  rescue Mitmachbox::ValidationError => e
    render_platform_error(e, :new)
  end

  def edit
    @form = Mitmachbox::WindowForm.from_window(@window)
    @breadcrumbs = breadcrumbs_for_window(t(".title"))
  end

  def update
    @form = Mitmachbox::WindowForm.new(form_params)
    return render_form(:edit) unless @form.valid?

    mitmachbox_client.windows.update(@deployment["id"], @window["id"], @form.to_api)

    redirect_to box_path, notice: saved_notice(t("adm.projekts.mitmachbox.boxes.window.updated"), @deployment)
  rescue Mitmachbox::ValidationError => e
    render_platform_error(e, :edit)
  end

  def destroy
    mitmachbox_client.windows.delete(@deployment["id"], @window["id"])

    redirect_to box_path, notice: t("adm.projekts.mitmachbox.boxes.window.deleted")
  end

  private

    def require_schedule_editable
      return if schedule_editable?

      redirect_to box_path, alert: t("adm.projekts.mitmachbox.errors.schedule_unsupported")
    end

    # The deployment of this phase's survey on this box. Required to change or
    # delete a window; on new and create it is optional (without it the
    # location picks or creates one).
    def set_deployment
      return if params[:deployment_id].blank? && %w[new create].include?(action_name)

      @deployment = @own_deployments.find { |deployment| deployment["id"].to_s == params[:deployment_id].to_s }
      redirect_to_box_not_found if @deployment.nil?
    end

    def set_window
      @window = Array(@deployment["windows"]).find { |window| window["id"].to_s == params[:id].to_s }
      redirect_to_box_not_found if @window.nil?
    end

    def redirect_to_box_not_found
      redirect_to box_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
    end

    def form_params
      params.fetch(:window, {}).permit(:kind, :date, :starts_at_minute, :ends_at_minute, :interval, :location, weekdays: [])
    end

    # An existing own deployment with the same location (case-insensitive,
    # trimmed): the window joins it instead of starting a second deployment.
    def own_deployment_at(location)
      wanted = normalize_location(location)
      @own_deployments.find { |deployment| normalize_location(deployment["location"]) == wanted }
    end

    def normalize_location(location)
      location.to_s.strip.downcase
    end

    # Re-render with 422: Turbo drops a 200 render of a form submission. The
    # form carries data-turbo="false" as well.
    def render_form(template)
      @breadcrumbs = breadcrumbs_for_window(t("adm.projekts.mitmachbox_box_windows.#{template}.title"))
      render template, status: :unprocessable_entity
    end

    def render_platform_error(error, template)
      @platform_error = mitmachbox_error_message(error)
      render_form(template)
    end

    # "Zeitfenster angelegt." plus, when needed, the budget warning of the new
    # plan and the note that the box picks the window up late.
    def saved_notice(text, deployment)
      [text, budget_warning, next_sync_note(deployment)].compact.join(" ")
    end

    # Reads the box's deployments again: the plan is the one after the write.
    # The write has succeeded by now, so a failing read only drops the warning.
    def budget_warning
      plan = Mitmachbox::ScheduleEstimate.plan(deployments: servable_deployments, normal_seconds: normal_seconds,
                                               now: Time.current)
      return unless plan[:over_budget]

      t("adm.projekts.mitmachbox.boxes.plan.over_budget", mb: view_context.mitmachbox_mb(plan[:total_mb]))
    rescue Mitmachbox::Error
      nil
    end

    # The saved window plays from the latest of its next start, the start of
    # its deployment and the start of the loan.
    def next_sync_note(deployment)
      now = Time.current
      window_start = Mitmachbox::NextSyncNote.next_window_start(@form.to_api.stringify_keys, now: now)
      return if window_start.nil?

      starts = [window_start, parse_time(deployment["starts_at"]), parse_time(@assignment["starts_at"])].compact
      Mitmachbox::NextSyncNote.text(next_sync_by: @assignment.dig("device", "next_sync_by"),
                                    normal_seconds: normal_seconds, starts_at: starts.max, now: now)
    end

    def normal_seconds
      @assignment.dig("device", "normal_sync_seconds")
    end

    def parse_time(iso)
      iso.present? ? Time.iso8601(iso) : nil
    end

    def breadcrumbs_for_window(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_deployments.title"), url: deployments_tab_path },
        { name: @assignment.dig("device", "serial"), url: box_path },
        { name: action_title }
      ]
    end
end
