require "rails_helper"

describe "Reporting a deficiency", type: :system do
  let(:user) { create(:user) }
  let!(:category) { create(:deficiency_report_category, name: "Streetlight") }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    set_setting("process.deficiency_reports", "active")
    # A saved place looks up its address; no spec goes out to the network.
    allow(Geocoder).to receive(:search).and_return([])
    login_as(user)
  end

  it "saves the report with the point set on the map" do
    visit new_deficiency_report_path

    find(".js-sheet-form textarea[name*='[title]']").set("Streetlight broken")
    find("#deficiency_report_category_selector label", text: "Streetlight").click
    find("[data-map]").click
    expect(find("[data-features-input-for]", visible: false).value).to include("Point")
    check "deficiency_report_resource_terms", allow_label_click: true
    click_button I18n.t("custom.user_resources.form.submit_button")

    expect(page).to have_content I18n.t("custom.deficiency_reports.create.flash_success")
    report = DeficiencyReport.sole
    expect(page).to have_current_path(deficiency_report_path(report))
    expect(report).to have_attributes(title: "Streetlight broken", author: user, category: category)
    expect(report.map_location.features.to_s).to include("Point")
  end
end
