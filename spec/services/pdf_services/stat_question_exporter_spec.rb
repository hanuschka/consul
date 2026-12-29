require "rails_helper"

describe PdfServices::StatQuestionExporter do
  let(:projekt) { create(:projekt, name: "Playground") }
  let(:phase) { create(:proposal_phase, projekt: projekt, phase_tab_name: "Collecting ideas") }
  let(:scope) { "custom.participation_stats.ai_question" }
  let(:answer) do
    "<h3>Main findings</h3>\n<p>Forty proposals arrived.</p>\n<ul><li>Alpha topic</li><li>Beta topic</li></ul>\nLoose closing words"
  end
  let(:stat_question) do
    create(:projekt_phase_stat_question, projekt_phase: phase, question: "How many proposals arrived?", answer: answer)
  end

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    it "returns a Prawn document that renders as a PDF" do
      pdf = described_class.new(stat_question).call

      expect(pdf).to be_a(Prawn::Document)
      expect(pdf.render).to start_with("%PDF")
    end

    it "writes the title, the projekt, the phase, the date, the question and the answer" do
      text = pdf_text(described_class.new(stat_question).call)

      expect(text).to include(I18n.t("#{scope}.pdf_title"))
      expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_projekt"), "Playground"))
      expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_phase"), "Collecting ideas"))
      expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_date"), stat_question.created_at.strftime("%d %b %Y %H:%M")))
      expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_question"), "How many proposals arrived?"))
      expect(text).to include("#{I18n.t("#{scope}.pdf_answer")}:")
    end

    it "renders headings, paragraphs, list items and loose text of the answer" do
      text = pdf_text(described_class.new(stat_question).call)

      expect(text).to include("Main findings")
      expect(text).to include("Forty proposals arrived.")
      expect(text).to include("• Alpha topic")
      expect(text).to include("• Beta topic")
      expect(text).to include("Loose closing words")
    end

    it "renders numbered lists, nested lists and tables of the answer" do
      stat_question.update!(answer: "<ol><li>First step<ul><li>Nested point</li></ul></li><li>Second step</li></ol>" \
                                    "<table><thead><tr><th>Topic</th><th>Votes</th></tr></thead>" \
                                    "<tbody><tr><td>Parks</td><td>12</td></tr></tbody></table>")

      text = pdf_text(described_class.new(stat_question).call)

      expect(text).to include("1. First step", "• Nested point", "2. Second step", "Topic | Votes", "Parks | 12")
      expect(text.scan("Nested point").size).to eq 1
    end
  end

  describe "characters beyond Western European" do
    let(:answer) { "<h3>Überblick →</h3><p>Pfeil → Кириллица „Grüße“ ß 😀</p><ul><li>Пункт 😀</li></ul>" }

    it "prints arrows, Cyrillic and German typography and leaves out emoji" do
      text = pdf_text(described_class.new(stat_question).call)

      expect(text).to include "Überblick →"
      expect(text).to include "Pfeil → Кириллица „Grüße“ ß"
      expect(text).to include "• Пункт"
      expect(text).not_to include "😀"
    end
  end
end
