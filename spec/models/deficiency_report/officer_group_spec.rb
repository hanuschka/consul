require "rails_helper"

describe DeficiencyReport::OfficerGroup do
  describe "removal" do
    it "leaves its reports without a responsible and pauses report profiles limited to it alone" do
      group = create(:deficiency_report_officer_group)
      other_group = create(:deficiency_report_officer_group)
      report = create(:deficiency_report, responsible: group)
      only_group_profile = create(:deficiency_report_report_profile, officer_group_ids: [group.id])
      shared_profile = create(:deficiency_report_report_profile, officer_group_ids: [group.id, other_group.id])

      group.destroy!

      expect(report.reload.responsible).to be_nil
      expect(only_group_profile.reload).to have_attributes(officer_group_ids: [], paused: true)
      expect(shared_profile.reload).to have_attributes(officer_group_ids: [other_group.id], paused: false)
    end
  end
end
