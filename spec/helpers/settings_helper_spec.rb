require "rails_helper"

describe SettingsHelper do
  describe "#allowed_to_post_on_behalf_of?" do
    let(:report) { build(:deficiency_report) }

    it "refuses a citizen for a report" do
      expect(helper.allowed_to_post_on_behalf_of?(create(:user), report)).to be(false)
    end

    it "allows an officer without managing all reports for a report" do
      officer = create(:deficiency_report_officer)

      expect(helper.allowed_to_post_on_behalf_of?(officer.user, report)).to be(true)
    end

    it "allows a deficiency report manager for a report" do
      user = create(:user)
      DeficiencyReportManager.create!(user: user)

      expect(helper.allowed_to_post_on_behalf_of?(user, report)).to be(true)
    end

    it "allows an administrator for a report" do
      expect(helper.allowed_to_post_on_behalf_of?(create(:administrator).user, report)).to be(true)
    end
  end
end
