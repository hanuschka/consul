require "rails_helper"

describe UserResources::FormComponent, type: :component, controller: DeficiencyReportsController do
  let(:deficiency_report) { DeficiencyReport.new }
  let(:component) do
    UserResources::FormComponent.new(deficiency_report, url: "/deficiency_reports", title: "New report")
  end

  before do
    set_setting("process.deficiency_reports", true)
    set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", nil)
  end

  describe "on behalf of card for a deficiency report" do
    it "is shown to a deficiency report officer" do
      sign_in(create(:deficiency_report_officer).user)

      render_inline component

      expect(page).to have_css "details.js-sheet-behalf"
      expect(page).to have_field "deficiency_report[on_behalf_of]", visible: :all
    end

    it "is not shown to a citizen" do
      sign_in(create(:user, :verified))

      render_inline component

      expect(page).not_to have_css "details.js-sheet-behalf"
      expect(page).not_to have_field "deficiency_report[on_behalf_of]", visible: :all
    end
  end

  describe "intake channel select" do
    before { sign_in(create(:deficiency_report_officer).user) }

    it "is shown when the setting is on and a channel exists" do
      set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)
      channel = create(:deficiency_report_intake_channel, name: "Telephone")

      render_inline component

      expect(page).to have_select "deficiency_report[deficiency_report_intake_channel_id]",
                                  with_options: [channel.name], visible: :all
    end

    it "is not shown when the setting is off" do
      create(:deficiency_report_intake_channel)

      render_inline component

      expect(page).not_to have_select "deficiency_report[deficiency_report_intake_channel_id]", visible: :all
    end

    it "is not shown when no channel exists" do
      set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)

      render_inline component

      expect(page).not_to have_select "deficiency_report[deficiency_report_intake_channel_id]", visible: :all
    end

    it "links the error of a missing channel to the select" do
      set_setting("deficiency_reports.intake_channel_required_for_on_behalf_of", true)
      create(:deficiency_report_intake_channel)
      deficiency_report.on_behalf_of = "Max Muster"
      deficiency_report.errors.add(:deficiency_report_intake_channel_id, :blank)

      render_inline component

      expect(page).to have_css "select[aria-invalid='true'][aria-describedby='sheet_behalf_intake_channel_error']"
      expect(page).to have_css "#sheet_behalf_intake_channel_error"
    end
  end
end
