require "rails_helper"

describe "Handing over an Anliegen with an unsaved answer", type: :system do
  let(:officer) { create(:deficiency_report_officer) }
  let!(:colleague) { create(:deficiency_report_officer) }
  let(:report) do
    create(:deficiency_report, responsible: officer, official_answer: "<p>Bisherige Antwort</p>")
  end
  let(:question) { I18n.t("adm.deficiency_reports.deficiency_reports.administer.unsaved_answer_confirm") }

  before do
    Setting["deficiency_reports.admins_must_assign_officer"] = "active"
    Setting["deficiency_reports.officers_see_all_reports"] = "active"
    login_as(officer.user)
    visit adm_deficiency_reports_deficiency_report_path(report)
    expect(page).to have_css(".ck-editor__editable", text: "Bisherige Antwort")
  end

  def hand_over
    within("turbo-frame#administer__responsible") do
      find("select").find("option[value='Officer:#{colleague.id}']").select_option
      find("[type=submit]").click
    end
  end

  it "asks first and keeps the text when the officer declines, then shows the read-only page" do
    page.execute_script(<<~JS)
      Object.values(window.App.HTMLEditor.instances).forEach((editor) => editor.setData("<p>Neue Antwort</p>"))
    JS

    dismiss_confirm(question) { hand_over }

    expect(page).to have_css(".ck-editor__editable", text: "Neue Antwort")
    expect(report.reload.responsible).to eq officer

    accept_confirm(question) { hand_over }

    expect(page).to have_css("#flash-messages", text: I18n.t("adm.attribute.update.success"))
    expect(page).to have_no_css("form[action$='update_official_answer']")
    expect(page).to have_content("Bisherige Antwort")
    expect(report.reload.responsible).to eq colleague
  end

  it "does not ask when the answer is unchanged, and leads to the list when the page is no longer readable" do
    Setting["deficiency_reports.officers_see_all_reports"] = ""

    hand_over

    expect(page).to have_current_path(adm_deficiency_reports_deficiency_reports_list_path)
    expect(page).to have_css("#flash-messages", text: I18n.t("adm.attribute.update.success"))
  end
end
