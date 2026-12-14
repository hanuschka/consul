module PdfServices
  class StatQuestionExporter
    include PdfServices::Fonts

    def initialize(stat_question)
      @stat_question = stat_question
    end

    def call
      Prawn::Document.new(page_size: "A4", margin: 45) do |pdf|
        setup_fonts(pdf)

        pdf.text I18n.t("custom.participation_stats.ai_question.pdf_title"), size: 20, style: :bold
        pdf.move_down 10

        projekt_phase = @stat_question.projekt_phase
        projekt = projekt_phase.projekt

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_projekt')}: ", styles: [:bold], size: 10 },
          { text: printable(pdf, projekt.title), size: 10 }
        ]
        pdf.move_down 4

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_phase')}: ", styles: [:bold], size: 10 },
          { text: printable(pdf, projekt_phase.title), size: 10 }
        ]
        pdf.move_down 4

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_date')}: ", styles: [:bold], size: 10 },
          { text: @stat_question.created_at.strftime("%d %b %Y %H:%M"), size: 10 }
        ]

        pdf.move_down 15
        pdf.text "#{I18n.t('custom.participation_stats.ai_question.pdf_question')}:", size: 14, style: :bold
        pdf.text printable(pdf, @stat_question.question), size: 10

        pdf.move_down 15
        pdf.text "#{I18n.t('custom.participation_stats.ai_question.pdf_answer')}:", size: 14, style: :bold
        pdf.move_down 5
        PdfServices::HtmlContentRenderer.new(pdf).render(@stat_question.answer.to_s)
      end
    end
  end
end
