require "rails_helper"

describe PdfServices::PollAllReportSectionsExporter do
  let(:poll) { create(:voting_phase, projekt: create(:projekt, name: "Neighbourhood survey")).poll }
  let(:reports) do
    [
      { "title" => "Participation overview",
        "content" => "<h3>Key findings</h3><p>Most votes came from the north.</p>" },
      { "title" => "Open answers",
        "content" => "<p>Residents asked for shade.</p><ul><li>More trees</li><li>Water taps</li></ul>" \
                     "<ol><li>First step<ul><li>Nested point</li></ul></li></ol>" \
                     "<table><tr><th>Topic</th><th>Votes</th></tr><tr><td>Parks</td><td>12</td></tr></table>" }
    ]
  end

  def pdf_pages(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map { |page| page.text.gsub(/\s+/, " ") }
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    it "returns a Prawn document that renders as a PDF" do
      pdf = described_class.new(poll, reports).call

      expect(pdf).to be_a(Prawn::Document)
      expect(pdf.render).to start_with("%PDF")
    end

    it "writes the report header once, on the first page" do
      travel_to(Time.zone.local(2026, 11, 29, 10, 30)) do
        pages = pdf_pages(described_class.new(poll, reports).call)

        expect(pages.first).to include(I18n.t("custom.polls.report.title"))
        expect(pages.first).to match(row_pattern(I18n.t("activerecord.models.poll.one"), "Neighbourhood survey"))
        expect(pages.first).to match(row_pattern(I18n.t("custom.participation_stats.ai_question.pdf_date"),
                                                 "29 Nov 2026 10:30"))
        expect(pages.last).not_to include(I18n.t("custom.polls.report.title"))
      end
    end

    it "puts every report section on its own page" do
      pdf = described_class.new(poll, reports).call
      pages = pdf_pages(pdf)

      expect(pdf.page_count).to eq 2
      expect(pages.first).to include("Participation overview", "Key findings", "Most votes came from the north.")
      expect(pages.first).not_to include("Open answers")
      expect(pages.last).to include("Open answers", "Residents asked for shade.", "• More trees", "• Water taps")
      expect(pages.last).to include("1. First step", "• Nested point", "Topic | Votes", "Parks | 12")
      expect(pages.last.scan("Nested point").size).to eq 1
      expect(pages.last).not_to include("Participation overview")
    end

    it "writes only the header when there are no report sections" do
      pdf = described_class.new(poll, []).call

      expect(pdf.page_count).to eq 1
      expect(pdf_pages(pdf).first).to include(I18n.t("custom.polls.report.title"))
    end
  end

  describe "characters beyond Western European" do
    let(:reports) { [{ "title" => "Bericht → Отчёт 😀", "content" => "<p>Pfeil → Кириллица „Grüße“ ß 😀</p>" }] }

    it "prints arrows, Cyrillic and German typography and leaves out emoji" do
      text = pdf_pages(described_class.new(poll, reports).call).join(" ")

      expect(text).to include "Bericht → Отчёт"
      expect(text).to include "Pfeil → Кириллица „Grüße“ ß"
      expect(text).not_to include "😀"
    end
  end
end
