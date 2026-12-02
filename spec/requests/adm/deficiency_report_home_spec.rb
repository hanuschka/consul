require "rails_helper"

describe "Deficiency report administration home", type: :request do
  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }

  let!(:open_status) { create(:deficiency_report_status, title: "Offen", given_order: 1) }
  let!(:in_progress_status) { create(:deficiency_report_status, title: "In Bearbeitung", given_order: 2) }
  let!(:done_status) do
    create(:deficiency_report_status, title: "Erledigt", given_order: 3, archive_reports: true)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(manager)
  end

  def stat_pills
    Nokogiri::HTML(response.body).css(".adm-stat-pill").map do |pill|
      [pill.at_css(".adm-stat-pill__label").text.strip, pill.at_css(".adm-stat-pill__value").text.strip]
    end
  end

  it "shows one pill per status that does not archive its reports" do
    create_list(:deficiency_report, 2, status: open_status)
    create_list(:deficiency_report, 3, status: in_progress_status)
    create(:deficiency_report, status: done_status)

    get adm_deficiency_reports_root_path

    expect(response).to have_http_status(:ok)
    labels = stat_pills.map(&:first)
    expect(stat_pills).to include(["Offen", "2"], ["In Bearbeitung", "3"])
    expect(labels).not_to include("Erledigt")
    expect(labels).not_to include(I18n.t("adm.deficiency_reports.home.stats.open"))
    expect(stat_pills).to include([I18n.t("adm.deficiency_reports.home.stats.closed"), "1"])
  end

  it "shows a status without reports with 0" do
    create(:deficiency_report, status: open_status)

    get adm_deficiency_reports_root_path

    expect(stat_pills).to include(["In Bearbeitung", "0"])
  end

  it "adds up to the reports that are not closed" do
    create_list(:deficiency_report, 2, status: open_status)
    create_list(:deficiency_report, 3, status: in_progress_status)
    create(:deficiency_report, status: done_status)

    get adm_deficiency_reports_root_path

    open_pills = stat_pills.select { |label, _| label.in?(["Offen", "In Bearbeitung"]) }
    open_total = open_pills.sum { |_, value| value.to_i }
    expect(open_total).to eq(DeficiencyReport.not_closed.count)
  end

  it "follows the order and titles set under Status" do
    open_status.update!(given_order: 2)
    in_progress_status.update!(given_order: 1, title: "Wird bearbeitet")

    get adm_deficiency_reports_root_path

    labels = stat_pills.map(&:first)
    expect(labels.index("Wird bearbeitet")).to be < labels.index("Offen")
    expect(labels).not_to include("In Bearbeitung")
  end
end
