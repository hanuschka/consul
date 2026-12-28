require "rails_helper"

describe "Filing a deficiency report on behalf of someone in the public form", type: :request do
  let!(:default_officer) { create(:deficiency_report_officer) }
  let!(:category)        { create(:deficiency_report_category, default_responsible: default_officer) }
  let(:officer)          { create(:deficiency_report_officer) }

  def submission_params(on_behalf: {})
    {
      deficiency_report: {
        deficiency_report_category_id: category.id,
        resource_terms: "1",
        translations_attributes: {
          "0" => {
            locale: "en", title: "Pothole on Main Street", description: "The hole gets deeper every week."
          }
        },
        map_location_attributes: {
          latitude: 50.7956, longitude: 7.2044, zoom: 12, rendering_library: "leaflet"
        }
      }.merge(on_behalf)
    }
  end

  before do
    create(:deficiency_report_status)
    set_setting("process.deficiency_reports", true)
    set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", nil)
    allow(Geocoder).to receive(:search).and_return([])
  end

  context "as an officer without managing all reports" do
    before { login_as(officer.user) }

    it "attributes the report to the person named and records the officer" do
      post deficiency_reports_path, params: submission_params(
        on_behalf: { on_behalf_of: "Max Muster", on_behalf_of_email: "max.muster@example.org" }
      )

      report = DeficiencyReport.last
      expect(report.author.email).to eq("max.muster@example.org")
      expect(report.on_behalf_of).to eq("Max Muster")
      expect(report.recorded_by).to eq(officer.user)
    end

    it "mails the person named about the account opened for them" do
      expect do
        post deficiency_reports_path, params: submission_params(
          on_behalf: { on_behalf_of: "Max Muster", on_behalf_of_email: "max.muster@example.org" }
        )
      end.to have_enqueued_mail(OnBehalfOfAccountMailer, :account_created)
    end

    it "assigns a report filed on behalf of someone to the filing officer" do
      post deficiency_reports_path, params: submission_params(on_behalf: { on_behalf_of: "Max Muster" })

      expect(DeficiencyReport.last.responsible).to eq(officer)
    end

    context "while the intake channel is required for reports filed on behalf of someone" do
      let!(:channel) { create(:deficiency_report_intake_channel) }

      before { set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true) }

      it "refuses the report without an intake channel" do
        params = submission_params(on_behalf: { on_behalf_of: "Max Muster" })

        expect { post deficiency_reports_path, params: params }.not_to change(DeficiencyReport, :count)

        expect(response.body).to include("sheet_behalf_intake_channel_error")
      end

      it "files the report with the chosen intake channel" do
        post deficiency_reports_path, params: submission_params(
          on_behalf: { on_behalf_of: "Max Muster", deficiency_report_intake_channel_id: channel.id }
        )

        expect(DeficiencyReport.last.intake_channel).to eq(channel)
      end
    end

    it "keeps the default assignment for the officer's own report" do
      post deficiency_reports_path, params: submission_params

      expect(DeficiencyReport.last.responsible).to eq(default_officer)
    end
  end

  context "as a citizen" do
    let(:citizen) { create(:user) }

    before { login_as(citizen) }

    it "keeps the citizen as author and opens no account for a submitted address" do
      expect do
        post deficiency_reports_path, params: submission_params(
          on_behalf: { on_behalf_of: "Max Muster", on_behalf_of_email: "max.muster@example.org" }
        )
      end.not_to change { User.where(email: "max.muster@example.org").count }

      report = DeficiencyReport.last
      expect(report.author).to eq(citizen)
      expect(report.responsible).to eq(default_officer)
    end

    it "still mails the citizen about their own report" do
      expect { post deficiency_reports_path, params: submission_params }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)
    end
  end
end
