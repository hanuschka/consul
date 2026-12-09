require "rails_helper"

describe PdfServices::AllStatQuestionsExporter do
  let(:projekt) { create(:projekt, name: "Playground") }
  let(:phase) { create(:proposal_phase, projekt: projekt, phase_tab_name: "Collecting ideas") }
  let(:scope) { "custom.participation_stats.ai_question" }

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    context "with answered and unanswered questions" do
      let!(:older) do
        create(:projekt_phase_stat_question, projekt_phase: phase, question: "Older question about parks",
                                             answer: "<p>Older answer text</p>", created_at: 2.days.ago)
      end
      let!(:newer) do
        create(:projekt_phase_stat_question, projekt_phase: phase, question: "Newer question about bikes",
                                             answer: "<h3>Bike findings</h3><ul><li>Racks wanted</li></ul>" \
                                                     "<ol><li>First step<ul><li>Nested point</li></ul></li></ol>" \
                                                     "<table><tr><th>Topic</th></tr><tr><td>Lanes</td></tr></table>")
      end

      before do
        create(:projekt_phase_stat_question, projekt_phase: phase, question: "Still pending question",
                                             answer: nil, status: :pending)
      end

      it "returns a Prawn document that renders as a PDF" do
        pdf = described_class.new(phase).call

        expect(pdf).to be_a(Prawn::Document)
        expect(pdf.render).to start_with("%PDF")
      end

      it "writes the header with the title, the projekt, the phase and the export time" do
        travel_to(Time.zone.local(2026, 11, 29, 10, 30)) do
          text = pdf_text(described_class.new(phase).call)

          expect(text).to include(I18n.t("#{scope}.pdf_all_questions_title"))
          expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_projekt"), "Playground"))
          expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_phase"), "Collecting ideas"))
          expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_exported_at"), "29 Nov 2026 10:30"))
        end
      end

      it "lists only the completed questions, newest first, one per page" do
        pdf = described_class.new(phase).call
        text = pdf_text(pdf)

        expect(pdf.page_count).to eq 2
        expect(text).to match(row_pattern("#{I18n.t("#{scope}.pdf_question")} 1", "Newer question about bikes"))
        expect(text).to match(row_pattern("#{I18n.t("#{scope}.pdf_question")} 2", "Older question about parks"))
        expect(text).not_to include("Still pending question")
        expect(text.index("Newer question about bikes")).to be < text.index("Older question about parks")
      end

      it "renders each answer and the date of each question" do
        text = pdf_text(described_class.new(phase).call)

        expect(text).to include("#{I18n.t("#{scope}.pdf_answer")}:")
        expect(text).to include("Bike findings")
        expect(text).to include("• Racks wanted")
        expect(text).to include("1. First step", "• Nested point", "Topic", "Lanes")
        expect(text.scan("Nested point").size).to eq 1
        expect(text).to include("Older answer text")
        expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_date"), older.created_at.strftime("%d %b %Y %H:%M")))
        expect(text).to match(row_pattern(I18n.t("#{scope}.pdf_date"), newer.created_at.strftime("%d %b %Y %H:%M")))
      end
    end

    context "without any answered question" do
      before { create(:projekt_phase_stat_question, projekt_phase: phase, answer: nil, status: :pending) }

      it "writes the empty notice on a single page" do
        pdf = described_class.new(phase).call

        expect(pdf.page_count).to eq 1
        expect(pdf_text(pdf)).to include(I18n.t("#{scope}.pdf_no_questions"))
      end
    end
  end

  describe "characters beyond Western European" do
    before do
      create(:projekt_phase_stat_question, projekt_phase: phase, question: "Frage → Вопрос 😀",
                                           answer: "<p>Pfeil → Кириллица „Grüße“ ß 😀</p>")
    end

    it "prints arrows, Cyrillic and German typography and leaves out emoji" do
      text = pdf_text(described_class.new(phase).call)

      expect(text).to include "Frage → Вопрос"
      expect(text).to include "Pfeil → Кириллица „Grüße“ ß"
      expect(text).not_to include "😀"
    end
  end
end
