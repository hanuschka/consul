require "rails_helper"

describe "Changing values in the list of deficiency reports", type: :system do
  let(:roads) { create(:deficiency_report_category, name: "Roads") }
  let(:parks) { create(:deficiency_report_category, name: "Parks") }
  let!(:potholes) { create(:deficiency_report_subcategory, category: roads, name: "Potholes") }
  let(:open_status) { create(:deficiency_report_status, title: "Open") }
  let!(:done_status) { create(:deficiency_report_status, title: "Done") }
  let!(:report) do
    create(:deficiency_report, title: "Broken lamp", status: open_status,
                               category: roads, subcategory: potholes)
  end
  let!(:other) { create(:deficiency_report, status: done_status, category: roads, title: "Full bin") }
  let(:row) { "#deficiency_report_#{report.id}" }

  before do
    create(:deficiency_report_subcategory, category: parks, name: "Benches")
    login_as(create(:administrator).user)
    page.current_window.resize_to(1400, 900)
    visit adm_deficiency_reports_deficiency_reports_list_path(deficiency_report_status_id: [open_status.id])
  end

  after { page.current_window.resize_to(1200, 800) }

  def save_dialog
    find("dialog[open] button[type=submit]").click
    expect(page).to have_no_css "dialog[open]"
  end

  it "changes the status, says who gets an email and keeps the filter, the columns and the focus" do
    expect(page).to have_css row
    expect(page).to have_no_css "#deficiency_report_#{other.id}"
    find("#edit_status_deficiency_report_#{report.id}").click

    within("dialog[open]") do
      expect(page).to have_content "Broken lamp"
      expect(page).to have_no_content report.author.name
      find(".adm-choice", text: "Done").click
      expect(page).to have_css "[role=status]", text: report.author.name
    end
    save_dialog

    expect(page).to have_css "#{row} td[data-field=status]", text: "Done"
    expect(page).to have_css "#{row} td[data-field=category]", visible: :hidden
    expect(page).to have_no_css "#deficiency_report_#{other.id}"
    expect(page.evaluate_script("document.activeElement.id"))
      .to eq "edit_status_deficiency_report_#{report.id}"
    expect(report.reload.status).to eq done_status
  end

  it "offers the subcategories of the chosen category" do
    find(".adm-column-selector__toggle").click
    find(".adm-column-selector__checkbox[data-field=category]").check
    find(".adm-column-selector__checkbox[data-field=subcategory]").check
    find("#edit_category_deficiency_report_#{report.id}").click

    within("dialog[open]") do
      expect(find(".adm-choice", text: "Potholes")).to have_css "input:checked"
      expect(page).to have_no_css ".adm-choice", text: "Benches"
      find(".adm-choice", text: "Parks").click
      expect(page).to have_no_css ".adm-choice", text: "Potholes"
      expect(find(".adm-choice", text: "No subcategory")).to have_css "input:checked"
      find(".adm-choice", text: "Benches").click
    end
    save_dialog

    expect(page).to have_css "#{row} td[data-field=category]", text: "Parks"
    expect(page).to have_css "#{row} td[data-field=subcategory]", text: "Benches"
  end

  it "filters a long list and hands the report over" do
    officers = Array.new(9) do |index|
      create(:deficiency_report_officer, user: create(:user, username: "Person #{index}"))
    end
    visit current_url
    find(".adm-column-selector__toggle").click
    find(".adm-column-selector__checkbox[data-field=responsible]").check
    find("#edit_responsible_deficiency_report_#{report.id}").click

    within("dialog[open]") do
      find("input[type=search]").set("person 4").send_keys(:enter)
      expect(page).to have_css ".adm-choice", count: 1
      find(".adm-choice", text: "Person 4").click
    end
    save_dialog

    expect(page).to have_css "#{row} td[data-field=responsible]", text: "Person 4"
    expect(report.reload.responsible).to eq officers[4]
  end
end
