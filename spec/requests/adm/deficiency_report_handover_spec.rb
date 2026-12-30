require "rails_helper"

describe "Handing an Anliegen over to a colleague in /adm", type: :request do
  let(:officer) { create(:deficiency_report_officer) }
  let(:colleague) { create(:deficiency_report_officer) }
  let(:report) { create(:deficiency_report, responsible: officer) }
  let(:report_path) { adm_deficiency_reports_deficiency_report_path(report) }
  let(:frame) do
    { "Turbo-Frame" => "administer__responsible" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["deficiency_reports.admins_must_assign_officer"] = "active"
    Setting["deficiency_reports.officers_see_all_reports"] = ""
    login_as(officer.user)
  end

  def hand_over_to(responsible)
    patch update_administer_adm_deficiency_reports_deficiency_report_path(report),
          params: { deficiency_report: { responsible: }}, headers: frame
  end

  def page
    Capybara.string(response.body)
  end

  it "shows the read-only page when the officer may still read it" do
    Setting["deficiency_reports.officers_see_all_reports"] = "active"

    hand_over_to("Officer:#{colleague.id}")

    expect(report.reload.responsible).to eq colleague
    expect(response).to redirect_to(report_path)

    get report_path, headers: frame

    expect(page).to have_css("meta[name='turbo-visit-control'][content='reload']", visible: :all)
    expect(page).to have_css("#flash-messages", text: I18n.t("adm.attribute.update.success"))
    expect(page).to have_no_css("form[action$='update_official_answer']")
  end

  it "leads to the list when the officer may no longer read it" do
    hand_over_to("Officer:#{colleague.id}")

    expect(response).to redirect_to(adm_deficiency_reports_deficiency_reports_list_path)

    get adm_deficiency_reports_deficiency_reports_list_path, headers: frame

    expect(page).to have_css("meta[name='turbo-visit-control'][content='reload']", visible: :all)
    expect(page).to have_css("#flash-messages", text: I18n.t("adm.attribute.update.success"))
  end

  it "stays on the form when the officer keeps the right to edit" do
    group = create(:deficiency_report_officer_group)
    create(:deficiency_report_officer_group_assignment, officer: officer, officer_group: group)

    hand_over_to("OfficerGroup:#{group.id}")

    expect(report.reload.responsible).to eq group
    expect(response).to have_http_status(:ok)
    expect(page).to have_css("turbo-frame#administer__responsible .input-success-message")
  end

  it "asks about an unsaved answer only where the right to edit can be lost" do
    get report_path

    expect(page).to have_css("form[data-controller='adm-deficiency-reports--handover']")

    officer.update!(manage_all: true)
    get report_path

    expect(page).to have_css("turbo-frame#administer__responsible form")
    expect(page).to have_no_css("form[data-controller='adm-deficiency-reports--handover']")
  end
end
