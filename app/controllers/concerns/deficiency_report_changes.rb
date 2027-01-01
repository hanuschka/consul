# Saves what staff change on a report, with the emails and the date that go with it. The report page
# and the list of reports both save through here, so a change has the same effect in both places.
module DeficiencyReportChanges
  private

    # The responsible comes as "Officer:12" or "OfficerGroup:3", nobody as an empty string. Without it
    # the responsibility stays as it is.
    def save_deficiency_report_changes(deficiency_report, attributes, responsible: nil)
      assign_responsible(deficiency_report, responsible) unless responsible.nil?
      return false unless deficiency_report.update(attributes)

      notifications = ::DeficiencyReports::ChangeNotifications.new(deficiency_report,
                                                                   changed_by: current_user)
      notifications.deliver_new_responsible if responsible_changed?(deficiency_report)

      if deficiency_report.saved_change_to_deficiency_report_status_id?
        notifications.deliver_status_change
        deficiency_report.update_column(:status_changed_at, Time.zone.now)
      end

      true
    end

    def assign_responsible(deficiency_report, value)
      new_responsible = find_responsible(value)
      return if deficiency_report.responsible == new_responsible

      deficiency_report.responsible = new_responsible
      deficiency_report.assigned_at = Time.zone.now
    end

    def responsible_changed?(deficiency_report)
      deficiency_report.saved_change_to_responsible_id? || deficiency_report.saved_change_to_responsible_type?
    end

    def find_responsible(value)
      type, id = value.split(":")

      case type
      when "OfficerGroup" then DeficiencyReport::OfficerGroup.find(id)
      when "Officer" then DeficiencyReport::Officer.find(id)
      end
    end
end
