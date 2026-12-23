class Adm::DeficiencyReports::HomeController < Adm::DeficiencyReports::BaseController
  def show
    authorize DeficiencyReport, :index?, policy_class: Adm::DeficiencyReports::DeficiencyReportPolicy

    @team_members = DeficiencyReport::Officer.includes(user: :image).order(:id)

    @intro_text = Setting["adm.deficiency_reports.intro_text"].presence ||
                  I18n.t("adm.section_settings.intro_text_defaults.deficiency_reports", default: nil)
    @notice = if Setting["adm.deficiency_reports.notice_active"].present?
                Setting["adm.deficiency_reports.notice_message"]
              end
    @contact_persons = SectionContactPerson.for_section("deficiency_reports")
    @pagy_activities, @activities = pagy(
      SectionActivity.for_section("deficiency_reports")
        .for_trackables("DeficiencyReport", scoped_deficiency_reports.select(:id)),
      limit: 10,
      page_key: "activity_page"
    )

    @stats = [
      { value: DeficiencyReport.count, label: t("adm.deficiency_reports.home.stats.total"), icon: "report" },
      { value: DeficiencyReport.where(created_at: Time.current.all_week).count,
        label: t("adm.deficiency_reports.home.stats.new_this_week"), icon: "new_releases" },
      *open_status_stats,
      { value: DeficiencyReport.closed.count, label: t("adm.deficiency_reports.home.stats.closed"), icon: "check_circle" }
    ]

    @breadcrumbs = [
      { name: t("adm.deficiency_reports.menu.items.home"), icon: "home" }
    ]
  end

  private

    # One pill per status that does not archive its reports, in the order set under "Status".
    # Together they count the same reports as DeficiencyReport.not_closed.
    def open_status_stats
      counts = DeficiencyReport.group(:deficiency_report_status_id).count

      DeficiencyReport::Status.where(archive_reports: false).includes(:translations).map do |status|
        { value: counts.fetch(status.id, 0), label: status.title, icon: "error" }
      end
    end
end
