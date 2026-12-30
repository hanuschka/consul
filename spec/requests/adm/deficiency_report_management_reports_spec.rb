require "rails_helper"

describe "Management report archive in the deficiency report administration", type: :request do
  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }
  let(:recipient_officer) { create(:deficiency_report_officer) }
  let(:other_officer) { create(:deficiency_report_officer) }
  let(:profile) { create(:deficiency_report_report_profile, recipient_user_ids: [recipient_officer.user_id]) }
  let(:anliegen) { create(:deficiency_report, title: "Laterne defekt") }
  let(:management_report) do
    DeficiencyReport::ManagementReport.create!(
      report_profile: profile, profile_name: profile.name, building_blocks: %w[incoming_and_closed],
      period_start: 7.days.ago, period_end: Time.current, status: :completed, generated_at: Time.current,
      figures: { "incoming_and_closed" => { "incoming" => 4, "closed" => 2 } },
      sections: [{ "building_block" => "incoming_and_closed",
                   "statements" => [{ "text" => "Mehr Meldungen zur Beleuchtung.", "report_ids" => [anliegen.id] }] }]
    )
  end

  before do
    create(:deficiency_report_status)
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  context "as a deficiency report manager" do
    before { login_as(manager) }

    it "lists the reports of a profile" do
      management_report

      get adm_deficiency_reports_report_profile_path(profile)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(adm_deficiency_reports_management_report_path(management_report))
    end

    it "creates a report on demand without sending it" do
      expect { post generate_adm_deficiency_reports_report_profile_path(profile) }
        .to change(DeficiencyReport::ManagementReport, :count).by(1)
        .and have_enqueued_job(DeficiencyReports::GenerateManagementReportJob)

      created = DeficiencyReport::ManagementReport.last
      expect(created).to be_manual
      expect(created.sent_at).to be_nil
      expect(response).to redirect_to(adm_deficiency_reports_report_profile_path(profile))
    end

    it "shows the report with figures from the data and links to the reports" do
      get adm_deficiency_reports_management_report_path(management_report)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Mehr Meldungen zur Beleuchtung.",
                                       adm_deficiency_reports_deficiency_report_path(anliegen.id),
                                       I18n.t("adm.deficiency_reports.management_reports.figures.incoming"))
    end

    it "compares the key figures with the previous period once the report has the values" do
      changed = I18n.t("adm.deficiency_reports.management_reports.figures.changed", difference: "+3")

      get adm_deficiency_reports_management_report_path(management_report)
      expect(response.body).not_to include(changed)

      management_report.figures["incoming_and_closed"]["incoming_previous_period"] = 1
      management_report.save!

      get adm_deficiency_reports_management_report_path(management_report)
      expect(response.body).to include(changed)
    end

    it "names the reports behind a statement by their title" do
      get adm_deficiency_reports_management_report_path(management_report)

      expect(response.body).to include("##{anliegen.id} Laterne defekt")
    end

    it "shows a report whose source was deleted by its number" do
      management_report
      anliegen.destroy!

      get adm_deficiency_reports_management_report_path(management_report)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("adm.deficiency_reports.management_reports.show.report_link", id: anliegen.id))
    end

    it "shows a report with all building blocks and no reports in the period" do
      management_report.update!(
        building_blocks: DeficiencyReport::ReportProfile::BUILDING_BLOCKS, sections: [],
        figures: { "incoming_and_closed" => { "incoming" => 0, "closed" => 0 }, "status_overview" => [],
                   "top_categories" => [], "open_and_overdue" => { "open" => 0, "overdue" => 0 }, "notable_items" => [] }
      )

      get adm_deficiency_reports_management_report_path(management_report)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("adm.deficiency_reports.management_reports.show.no_statements"))
    end

    it "shows that a failed report could not be created, without the technical error" do
      management_report.update!(status: :failed, error_message: "Faraday::TimeoutError: execution expired")

      get adm_deficiency_reports_management_report_path(management_report)

      expect(response.body).to include(I18n.t("adm.deficiency_reports.management_reports.show.failed"))
      expect(response.body).not_to include("Faraday::TimeoutError")
    end

    it "creates a report on demand that is sent to the recipients" do
      post generate_adm_deficiency_reports_report_profile_path(profile), params: { deliver: "1" }

      expect(DeficiencyReport::ManagementReport.last).to be_deliver
    end

    it "retries a failed report" do
      management_report.update!(status: :failed, error_message: "provider down")

      expect { post retry_adm_deficiency_reports_management_report_path(management_report) }
        .to have_enqueued_job(DeficiencyReports::GenerateManagementReportJob)

      expect(management_report.reload).to be_pending
      expect(management_report.error_message).to be_nil
    end

    it "does not retry a report that was created" do
      expect { post retry_adm_deficiency_reports_management_report_path(management_report) }
        .not_to have_enqueued_job(DeficiencyReports::GenerateManagementReportJob)
    end

    it "downloads the report as PDF" do
      get adm_deficiency_reports_management_report_path(management_report, format: :pdf)

      expect(response.media_type).to eq "application/pdf"
      text = PDF::Reader.new(StringIO.new(response.body)).pages.map(&:text).join(" ").squeeze(" ")
      expect(text).to include("Mehr Meldungen zur Beleuchtung.", "##{anliegen.id}")
    end
  end

  context "as an officer who receives the profile" do
    before { login_as(recipient_officer.user) }

    it "can open the report" do
      get adm_deficiency_reports_management_report_path(management_report)

      expect(response).to have_http_status(:ok)
    end

    it "does not see the title of a report they may not open" do
      Setting["deficiency_reports.admins_must_assign_officer"] = true
      Setting["deficiency_reports.officers_see_all_reports"] = nil

      get adm_deficiency_reports_management_report_path(management_report)

      expect(response.body).not_to include("Laterne defekt")
      expect(response.body).to include(I18n.t("adm.deficiency_reports.management_reports.show.report_link", id: anliegen.id))
    end

    it "cannot open the archive or create reports" do
      get adm_deficiency_reports_report_profile_path(profile)
      expect(response).to redirect_to(adm_deficiency_reports_root_path)

      expect { post generate_adm_deficiency_reports_report_profile_path(profile) }
        .not_to change(DeficiencyReport::ManagementReport, :count)
    end
  end

  context "as an officer who does not receive the profile" do
    before { login_as(other_officer.user) }

    it "cannot open the report" do
      get adm_deficiency_reports_management_report_path(management_report)

      expect(response).to redirect_to(adm_deficiency_reports_root_path)
    end
  end
end
