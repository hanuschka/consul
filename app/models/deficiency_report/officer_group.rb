class DeficiencyReport::OfficerGroup < ApplicationRecord
  has_many :officer_group_assignments, class_name: "DeficiencyReport::OfficerGroupAssignment",
    foreign_key: "deficiency_report_officer_group_id", dependent: :destroy
  has_many :officers, through: :officer_group_assignments, class_name: "DeficiencyReport::Officer"

  before_destroy :release_responsibilities

  private

    # Its reports and defaults stay, without a responsible; management-report
    # profiles limited to it lose it.
    def release_responsibilities
      DeficiencyReports::ReleaseResponsibleService.call(self)
      DeficiencyReport::ReportProfile.remove_officer_group(id)
    end
end
