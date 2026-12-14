module PdfServices
  class AllStatQuestionsExporter
    include PdfServices::Fonts

    def initialize(projekt_phase)
      @projekt_phase = projekt_phase
    end

    def call
      Prawn::Document.new(page_size: "A4", margin: 45) do |pdf|
        setup_fonts(pdf)

        pdf.text I18n.t("custom.participation_stats.ai_question.pdf_all_questions_title"), size: 20, style: :bold
        pdf.move_down 10

        projekt = @projekt_phase.projekt

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_projekt')}: ", styles: [:bold], size: 10 },
          { text: printable(pdf, projekt.title), size: 10 }
        ]
        pdf.move_down 4

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_phase')}: ", styles: [:bold], size: 10 },
          { text: printable(pdf, @projekt_phase.title), size: 10 }
        ]
        pdf.move_down 4

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_exported_at')}: ", styles: [:bold], size: 10 },
          { text: Time.current.strftime("%d %b %Y %H:%M"), size: 10 }
        ]

        pdf.move_down 20

        stat_questions = @projekt_phase.stat_questions.answered.by_newest

        if stat_questions.any?
          stat_questions.each_with_index do |stat_question, index|
            render_question(pdf, stat_question, index)
            pdf.start_new_page if index < stat_questions.count - 1
          end
        else
          pdf.text I18n.t("custom.participation_stats.ai_question.pdf_no_questions"), size: 12, style: :italic
        end
      end
    end

    private

    def render_question(pdf, stat_question, index)
      pdf.formatted_text [
        { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_question')} #{index + 1}:", size: 14, styles: [:bold] }
      ]
      pdf.move_down 10

      pdf.text printable(pdf, stat_question.question), size: 10
      pdf.move_down 10

      pdf.text "#{I18n.t('custom.participation_stats.ai_question.pdf_answer')}:", size: 12, style: :bold
      pdf.move_down 5

      PdfServices::HtmlContentRenderer.new(pdf).render(stat_question.answer.to_s)

      pdf.move_down 10
      pdf.formatted_text [
        { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_date')}: ", styles: [:bold], size: 9 },
        { text: stat_question.created_at.strftime("%d %b %Y %H:%M"), size: 9 }
      ]
    end
  end
end
