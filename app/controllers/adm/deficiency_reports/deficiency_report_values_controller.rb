# Changes one value of a report from the list of reports. The report page offers the same values.
class Adm::DeficiencyReports::DeficiencyReportValuesController < Adm::DeficiencyReports::BaseController
  include DeficiencyReportChanges

  ATTRIBUTES = {
    "status" => %i[deficiency_report_status_id],
    "category" => %i[deficiency_report_category_id deficiency_report_subcategory_id],
    "intake_channel" => %i[deficiency_report_intake_channel_id],
    "responsible" => %i[responsible]
  }.freeze

  before_action :set_deficiency_report

  # The list may be older than the report: a colleague can have taken it over in the meantime.
  rescue_from Pundit::NotAuthorizedError do |exception|
    if turbo_frame_request?
      render :not_allowed, formats: :html, status: :forbidden
    else
      handle_not_authorized(exception, deficiency_report_role? ? adm_deficiency_reports_root_path : root_path)
    end
  end

  def edit
    return if turbo_frame_request?

    redirect_to adm_deficiency_reports_deficiency_report_path(@deficiency_report)
  end

  def update
    values = params.expect(deficiency_report: ATTRIBUTES[@part])
    @choice_missing = !helpers.deficiency_report_choices_offered?(@deficiency_report, values)

    if !@choice_missing && save_deficiency_report_changes(@deficiency_report, values.except(:responsible),
                                                          responsible: values[:responsible])
      render turbo_stream: changed_row
    else
      render :edit, formats: :html, status: :unprocessable_entity
    end
  end

  private

    def set_deficiency_report
      @deficiency_report = DeficiencyReport.find(params[:deficiency_report_id])
      authorize @deficiency_report, :update?, policy_class: Adm::DeficiencyReports::DeficiencyReportPolicy

      @part = params[:part].to_s
      head :not_found unless ATTRIBUTES.key?(@part) && helpers.deficiency_report_value_editable?(@part)
    end

    # The whole row, because a change also moves dates, the subcategory and the pencils.
    def changed_row
      policy = Adm::DeficiencyReports::DeficiencyReportPolicy.new(current_user, @deficiency_report)
      return row if policy.update?

      return [row, handover_message(:readable)] if policy.show?

      [turbo_stream.remove(@deficiency_report), handover_message(:gone)]
    end

    def row
      turbo_stream.replace(@deficiency_report,
                           partial: "adm/deficiency_reports/deficiency_reports/deficiency_report_row",
                           locals: { deficiency_report: @deficiency_report })
    end

    # Takes the focus, the pencil it came from is gone.
    def handover_message(outcome)
      message = t("adm.deficiency_reports.deficiency_report_values.handed_over.#{outcome}",
                  title: @deficiency_report.title)
      flash_message = helpers.render(Kern::FlashComponent.new(flash: { notice: message }))

      turbo_stream.update("flash-messages",
                          html: helpers.tag.div(flash_message, tabindex: -1, autofocus: true))
    end
end
