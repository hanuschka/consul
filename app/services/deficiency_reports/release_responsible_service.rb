# Unassigns an officer or officer group that is being removed from the team:
# its reports (hidden ones too) and the categories, subcategories and districts
# that named it as default responsible are left without a responsible and can
# be reassigned. update_all on purpose: a team change sends no mails and writes
# no audits for the reports it touches.
class DeficiencyReports::ReleaseResponsibleService < ApplicationService
  def initialize(responsible)
    @responsible = responsible
  end

  def call
    DeficiencyReport
      .with_hidden
      .where(responsible: @responsible)
      .update_all(responsible_type: nil, responsible_id: nil)

    DeficiencyReport::Category
      .where(default_responsible: @responsible)
      .update_all(default_responsible_type: nil, default_responsible_id: nil)

    DeficiencyReport::Subcategory
      .where(default_responsible: @responsible)
      .update_all(default_responsible_type: nil, default_responsible_id: nil)

    RegisteredAddress::District
      .where(default_deficiency_report_responsible: @responsible)
      .update_all(default_deficiency_report_responsible_type: nil, default_deficiency_report_responsible_id: nil)
  end
end
