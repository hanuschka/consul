require "rails_helper"

describe DeficiencyReport::ManagementReport do
  let(:management_report) do
    described_class.new(
      building_blocks: %w[status_overview incoming_and_closed open_and_overdue],
      figures: { "incoming_and_closed" => { "incoming" => 4, "closed" => 2 },
                 "open_and_overdue" => { "open" => 7, "overdue" => 1 },
                 "status_overview" => [{ "name" => "Received", "count" => 8 }, { "name" => "Closed", "count" => 2 }] }
    )
  end

  describe "#key_figures" do
    it "returns the single figures and marks overdue reports as a warning" do
      expect(management_report.key_figures.map { |row| row.values_at(:key, :value, :warning) })
        .to eq [["incoming", 4, false], ["closed", 2, false], ["open", 7, false], ["overdue", 1, true]]
    end

    it "does not warn when nothing is overdue" do
      management_report.figures["open_and_overdue"]["overdue"] = 0

      expect(management_report.key_figures.pluck(:warning)).to all(be false)
    end

    it "leaves out building blocks the report does not have" do
      management_report.building_blocks = %w[open_and_overdue]

      expect(management_report.key_figures.pluck(:key)).to eq %w[open overdue]
    end
  end

  describe "the comparison with the previous period" do
    let(:scope) { "adm.deficiency_reports.management_reports.figures" }

    it "names the difference, and says when there is none" do
      management_report.figures["incoming_and_closed"]
                       .merge!("incoming_previous_period" => 1, "closed_previous_period" => 2)
      management_report.figures["open_and_overdue"]
                       .merge!("open_previous_period" => 10, "overdue_previous_period" => 0)

      expect(management_report.key_figures.pluck(:change))
        .to eq [I18n.t("#{scope}.changed", difference: "+3"), I18n.t("#{scope}.unchanged"),
                I18n.t("#{scope}.changed", difference: "−3"), I18n.t("#{scope}.changed", difference: "+1")]
    end

    it "is left out for reports without a previous value" do
      expect(management_report.key_figures.pluck(:change)).to all(be_nil)
    end
  end

  describe "#bar_rows" do
    it "measures the bars against the largest value" do
      expect(management_report.bar_rows("status_overview").pluck(:label, :percent))
        .to eq [["Received", 100], ["Closed", 25]]
    end

    it "copes with zeros and with missing figures" do
      management_report.figures["status_overview"] = [{ "name" => "Received", "count" => 0 }]

      expect(management_report.bar_rows("status_overview").pluck(:percent)).to eq [0]
      expect(management_report.bar_rows("top_categories")).to eq []
    end
  end
end
