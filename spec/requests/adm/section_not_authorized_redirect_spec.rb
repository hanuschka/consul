require "rails_helper"

describe "Refused access to an /adm section", type: :request do
  let(:user) { create(:user) }

  context "with a logged-in user who has no role in the section" do
    before { login_as(user) }

    it "sends them from the Mängelmelder to the home page instead of back into the section" do
      get adm_deficiency_reports_root_path

      expect(response).to redirect_to(root_path)
    end

    it "sends them from a Mängelmelder report link to the home page" do
      report = create(:deficiency_report)

      get adm_deficiency_reports_deficiency_report_path(report)

      expect(response).to redirect_to(root_path)
    end

    it "sends them from the ideas to the home page" do
      get adm_ideas_root_path

      expect(response).to redirect_to(root_path)
    end

    it "sends them from the landing pages to the home page" do
      get adm_landing_pages_root_path

      expect(response).to redirect_to(root_path)
    end
  end

  context "with an officer refused a single Mängelmelder page" do
    it "keeps the Mängelmelder start page as the way back" do
      login_as(create(:deficiency_report_officer).user)

      get adm_deficiency_reports_settings_path

      expect(response).to redirect_to(adm_deficiency_reports_root_path)
    end
  end
end
