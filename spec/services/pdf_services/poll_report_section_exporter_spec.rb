require "rails_helper"

describe PdfServices::PollReportSectionExporter do
  let(:poll) { create(:voting_phase, projekt: create(:projekt, name: "Neighbourhood survey")).poll }
  let(:report) do
    {
      "title" => "Participation overview",
      "content" => "<h3>Key findings</h3>\n<p>Most votes came from the north.</p>\n" \
                   "<ul><li>High turnout</li><li>Many comments</li></ul>\nLoose closing words"
    }
  end

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    it "returns a Prawn document that renders as a PDF" do
      pdf = described_class.new(poll, report).call

      expect(pdf).to be_a(Prawn::Document)
      expect(pdf.render).to start_with("%PDF")
    end

    it "writes the report title, the poll name, the date and the section title" do
      travel_to(Time.zone.local(2026, 11, 29, 10, 30)) do
        text = pdf_text(described_class.new(poll, report).call)

        expect(text).to include(I18n.t("custom.polls.report.title"))
        expect(text).to match(row_pattern(I18n.t("activerecord.models.poll.one"), "Neighbourhood survey"))
        expect(text).to match(row_pattern(I18n.t("custom.participation_stats.ai_question.pdf_date"), "29 Nov 2026 10:30"))
        expect(text).to include("Participation overview")
      end
    end

    it "renders headings, paragraphs, list items and loose text of the content" do
      text = pdf_text(described_class.new(poll, report).call)

      expect(text).to include("Key findings")
      expect(text).to include("Most votes came from the north.")
      expect(text).to include("• High turnout")
      expect(text).to include("• Many comments")
      expect(text).to include("Loose closing words")
    end

    it "renders numbered lists, nested lists and tables of the content" do
      html = "<ol><li>First step<ul><li>Nested point</li></ul></li><li>Second step</li></ol>" \
             "<table><thead><tr><th>Topic</th><th>Votes</th></tr></thead>" \
             "<tbody><tr><td>Parks</td><td>12</td></tr></tbody></table>"

      text = pdf_text(described_class.new(poll, { "title" => "Section", "content" => html }).call)

      expect(text).to include("1. First step", "• Nested point", "2. Second step", "Topic | Votes", "Parks | 12")
      expect(text.scan("Nested point").size).to eq 1
    end

    it "renders only the title when the section has no content" do
      text = pdf_text(described_class.new(poll, { "title" => "Empty section", "content" => nil }).call)

      expect(text).to include("Empty section")
    end
  end

  describe "characters beyond Western European" do
    let(:report) { { "title" => "Bericht → Отчёт 😀", "content" => "<p>Pfeil → Кириллица „Grüße“ ß 😀</p>" } }

    it "prints arrows, Cyrillic and German typography and leaves out emoji" do
      text = pdf_text(described_class.new(poll, report).call)

      expect(text).to include "Bericht → Отчёт"
      expect(text).to include "Pfeil → Кириллица „Grüße“ ß"
      expect(text).not_to include "😀"
    end
  end
end
