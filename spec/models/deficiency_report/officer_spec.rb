require "rails_helper"

describe DeficiencyReport::Officer do
  describe "removal from the team" do
    it "leaves its reports and defaults without a responsible and keeps the user account" do
      officer = create(:deficiency_report_officer)
      colleague = create(:deficiency_report_officer)
      report = create(:deficiency_report, responsible: officer)
      hidden_report = create(:deficiency_report, responsible: officer, hidden_at: Time.current)
      colleagues_report = create(:deficiency_report, responsible: colleague)
      category = create(:deficiency_report_category, default_responsible: officer)
      subcategory = create(:deficiency_report_subcategory, default_responsible: officer)
      district = create(:registered_address_district, default_deficiency_report_responsible: officer)

      officer.destroy!

      expect(
        DeficiencyReport.with_hidden.where(id: [report.id, hidden_report.id]).pluck(:responsible_type, :responsible_id)
      ).to eq [[nil, nil], [nil, nil]]
      expect(colleagues_report.reload.responsible).to eq colleague
      expect(category.reload.default_responsible).to be_nil
      expect(subcategory.reload.default_responsible).to be_nil
      expect(district.reload.default_deficiency_report_responsible).to be_nil
      expect(User.exists?(officer.user_id)).to be true
    end
  end
end
