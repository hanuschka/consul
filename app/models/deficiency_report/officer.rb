class DeficiencyReport::Officer < ApplicationRecord
  belongs_to :user

  has_many :officer_group_assignments, class_name: "DeficiencyReport::OfficerGroupAssignment",
    foreign_key: :deficiency_report_officer_id, dependent: :destroy
  has_many :officer_groups, through: :officer_group_assignments

  before_destroy :release_responsibilities

  def name
    user&.name || I18n.t("shared.author_info.author_deleted")
  end

  def email
    user&.email || I18n.t("shared.author_info.email_deleted")
  end

  private

    # Its reports and defaults stay, without a responsible; its user account stays too.
    def release_responsibilities
      DeficiencyReports::ReleaseResponsibleService.call(self)
    end
end
