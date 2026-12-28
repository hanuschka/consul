require "rails_helper"

describe "Filing an Anliegen in /adm as an officer", type: :request do
  let(:officer) { create(:deficiency_report_officer) }
  let(:category) { create(:deficiency_report_category) }

  def create_params
    {
      deficiency_report: {
        title: "Laterne defekt",
        description: "Die Straßenlaterne vor Hausnummer 12 ist ausgefallen.",
        on_behalf_of: "Max Muster",
        deficiency_report_category_id: category.id,
        map_location_attributes: { latitude: "50.1", longitude: "7.1" }
      }
    }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("deficiency_reports.map_location_required", nil)
    set_setting("deficiency_reports.admins_must_assign_officer", true)
    create(:deficiency_report_status)
    login_as(officer.user)
  end

  it "opens the form without managing all reports" do
    get new_adm_deficiency_reports_deficiency_report_path

    expect(response).to have_http_status(:ok)
  end

  it "assigns the report to the filing officer instead of the category default" do
    category.update!(default_responsible: create(:deficiency_report_officer))

    expect { post adm_deficiency_reports_deficiency_reports_path, params: create_params }
      .to change(DeficiencyReport, :count).by(1)

    report = DeficiencyReport.last
    expect(report.responsible).to eq(officer)
    expect(report.assigned_at).to be_present
    expect(report.on_behalf_of).to eq("Max Muster")
  end

  it "lists the filed report for the officer while assignment is enforced" do
    post adm_deficiency_reports_deficiency_reports_path, params: create_params

    get adm_deficiency_reports_deficiency_reports_path

    expect(response.body).to include("Laterne defekt")
  end

  it "keeps the default assignment when an officer who manages all reports files it" do
    officer.update!(manage_all: true)
    default_officer = create(:deficiency_report_officer)
    category.update!(default_responsible: default_officer)

    post adm_deficiency_reports_deficiency_reports_path, params: create_params

    expect(DeficiencyReport.last.responsible).to eq(default_officer)
  end

  it "keeps the default assignment when a manager who is not an officer files it" do
    manager = create(:user).tap { |user| DeficiencyReportManager.create!(user: user) }
    default_officer = create(:deficiency_report_officer)
    category.update!(default_responsible: default_officer)
    login_as(manager)

    post adm_deficiency_reports_deficiency_reports_path, params: create_params

    expect(DeficiencyReport.last.responsible).to eq(default_officer)
  end
end
