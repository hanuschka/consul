require "rails_helper"

describe PdfServices::DeficiencyReportManagementReportExporter do
  let(:host) { "example.org" }
  let(:scope) { "adm.deficiency_reports.management_reports" }
  let(:profile) { create(:deficiency_report_report_profile, name: "Weekly north") }
  let(:period_start) { Time.zone.local(2026, 11, 2, 8, 0) }
  let(:period_end) { Time.zone.local(2026, 11, 9, 8, 0) }
  let(:building_blocks) { DeficiencyReport::ReportProfile::BUILDING_BLOCKS }
  let(:figures) do
    {
      "incoming_and_closed" => { "incoming" => 4, "closed" => 2 },
      "status_overview" => [{ "name" => "Received", "count" => 3 }, { "name" => "In progress", "count" => 1 }],
      "top_categories" => [{ "name" => "Street lighting", "count" => 5 }],
      "open_and_overdue" => { "open" => 7, "overdue" => 1 },
      "notable_items" => [{ "id" => 42, "title" => "Broken lamp", "comments" => 2, "supports" => 3 }]
    }
  end
  let(:sections) do
    [
      { "building_block" => "frequent_topics",
        "statements" => [
          { "text" => "Many reports concern street lighting.", "report_ids" => [42, 43] },
          { "text" => "Fees & <b>signs</b> were mentioned.", "report_ids" => [] }
        ] }
    ]
  end
  let(:management_report) do
    DeficiencyReport::ManagementReport.create!(
      report_profile: profile, profile_name: "Weekly north", building_blocks: building_blocks,
      period_start: period_start, period_end: period_end, status: :completed, generated_at: period_end,
      figures: figures, sections: sections
    )
  end

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  def key_figure_labels
    %w[incoming closed open overdue].map { |key| Regexp.escape(I18n.t("#{scope}.figures.#{key}")) }.join(" ")
  end

  describe "#call" do
    it "returns a Prawn document that renders as a PDF" do
      pdf = described_class.new(management_report, host).call

      expect(pdf).to be_a(Prawn::Document)
      expect(pdf.render).to start_with("%PDF")
    end

    it "writes the banner, the meta card, the AI notice and a heading per building block" do
      text = pdf_text(described_class.new(management_report, host).call)

      expect(text).to include(I18n.t("#{scope}.show.title", name: "Weekly north"))
      expect(text).to match(row_pattern(I18n.t("#{scope}.show.period"), management_report.period_text))
      expect(text).to match(row_pattern(I18n.t("#{scope}.show.generated_at"), I18n.l(period_end, format: :short)))
      expect(text).to include(I18n.t("#{scope}.show.ai_notice").first(30))
      building_blocks.each do |building_block|
        expect(text).to include(I18n.t("#{scope}.sections.#{building_block}"))
      end
    end

    it "writes the figure rows of each building block" do
      text = pdf_text(described_class.new(management_report, host).call)

      expect(text).to match(/4 2 7 1 #{key_figure_labels}/)
      expect(text).to include("Received 3", "In progress 1", "Street lighting 5")
      expect(text).to include("#42 Broken lamp #{I18n.t("#{scope}.figures.comments", count: 2)}, " \
                              "#{I18n.t("#{scope}.figures.supports", count: 3)}")
    end

    it "writes the change since the previous period into the tiles" do
      figures["incoming_and_closed"]["incoming_previous_period"] = 1

      text = pdf_text(described_class.new(management_report, host).call)

      expect(text).to include(I18n.t("#{scope}.figures.changed", difference: "+3"))
    end

    it "keeps the text above the footer and gives every page after the first a top margin" do
      statements = Array.new(40) { |i| { "text" => "Statement number #{i}. " * 8, "report_ids" => [42] } }
      management_report.update!(sections: [{ "building_block" => "frequent_topics", "statements" => statements }])

      pages = PDF::Reader.new(StringIO.new(described_class.new(management_report, host).call.render)).pages

      expect(pages.size).to be > 2
      pages.each_with_index do |page, index|
        positions = page.runs.reject { |run| run.text.match?(%r{\A\d+ / \d+\z}) }.map(&:y)

        expect(positions.min).to be > 40
        expect(positions.max).to be < 842 - 36 if index.positive?
      end
    end

    it "writes the statements with their report links and escapes markup characters" do
      text = pdf_text(described_class.new(management_report, host).call)

      expect(text).to include("Many reports concern street lighting.")
      expect(text).to include("#42", "#43")
      expect(text).to include("Fees & <b>signs</b> were mentioned.")
    end

    it "renders only the building blocks of the report, even if figures exist for others" do
      management_report.update!(building_blocks: %w[open_and_overdue])

      text = pdf_text(described_class.new(management_report, host).call)

      expect(text).to include(I18n.t("#{scope}.sections.open_and_overdue"))
      expect(text).to include(I18n.t("#{scope}.figures.open"))
      expect(text).not_to include(I18n.t("#{scope}.sections.incoming_and_closed"))
      expect(text).not_to include(I18n.t("#{scope}.figures.incoming"))
    end

    it "writes a heading without figure rows or links for a block that has only a plain statement" do
      management_report.update!(
        building_blocks: %w[frequent_topics], figures: {},
        sections: [{ "building_block" => "frequent_topics",
                     "statements" => [{ "text" => "Only a plain statement.", "report_ids" => [] }] }]
      )

      text = pdf_text(described_class.new(management_report, host).call)

      expect(text).to include(I18n.t("#{scope}.sections.frequent_topics"))
      expect(text).to include("Only a plain statement.")
      expect(text).not_to include("(#")
    end
  end
end
