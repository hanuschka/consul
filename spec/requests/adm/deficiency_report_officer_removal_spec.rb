require "rails_helper"

describe "Removing an officer from the Mängelmelder team in /adm", type: :request do
  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }

  before do
    create(:deficiency_report_status)
    set_setting("process.deficiency_reports", true)
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "removes an officer responsible for a report, which still opens in /adm and on the site" do
    officer = create(:deficiency_report_officer)
    report = create(:deficiency_report, admin_accepted: true, responsible: officer)
    login_as(manager)

    delete adm_deficiency_reports_officer_path(officer)

    expect(response).to redirect_to(adm_deficiency_reports_officers_path)
    expect(DeficiencyReport::Officer.exists?(officer.id)).to be false

    get adm_deficiency_reports_deficiency_report_path(report)

    expect(response).to have_http_status(:ok)

    get deficiency_report_path(report)

    expect(response).to have_http_status(:ok)
  end
end
