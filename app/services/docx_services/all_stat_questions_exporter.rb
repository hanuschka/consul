module DocxServices
  class AllStatQuestionsExporter
    def initialize(projekt_phase)
      @projekt_phase = projekt_phase
    end

    def call
      @document = DocxServices::TemplateDocument.new
      build_document

      @document.to_bytes
    end

    private

      def build_document
        @document.add_heading(I18n.t("custom.participation_stats.ai_question.pdf_all_questions_title"), 1)
        @document.add_horizontal_line

        @document.add_paragraph(
          "#{I18n.t("custom.participation_stats.ai_question.pdf_projekt")}: #{@projekt_phase.projekt.title}"
        )
        @document.add_paragraph(
          "#{I18n.t("custom.participation_stats.ai_question.pdf_phase")}: #{@projekt_phase.title}"
        )
        @document.add_paragraph(
          "#{I18n.t("custom.participation_stats.ai_question.pdf_exported_at")}: " \
          "#{Time.current.strftime("%d.%m.%Y %H:%M")}"
        )
        @document.add_horizontal_line

        add_questions
      end

      def add_questions
        stat_questions = @projekt_phase.stat_questions.answered.by_newest

        if stat_questions.any?
          stat_questions.each_with_index do |question, index|
            add_question(question, index)
          end
        else
          @document.add_paragraph(I18n.t("custom.participation_stats.ai_question.pdf_no_questions"))
        end
      end

      def add_question(question, index)
        @document.add_paragraph("")
        @document.add_heading("#{I18n.t("custom.participation_stats.ai_question.pdf_question")} #{index + 1}", 2)

        @document.add_paragraph(question.question)
        @document.add_paragraph("")

        @document.add_paragraph(I18n.t("custom.participation_stats.ai_question.pdf_answer"), :bold)
        @document.add_paragraph("")

        @document.add_html(question.answer.to_s)

        @document.add_paragraph("")
        @document.add_paragraph(
          "#{I18n.t("custom.participation_stats.ai_question.pdf_date")}: " \
          "#{question.created_at.strftime("%d.%m.%Y %H:%M")}"
        )
        @document.add_horizontal_line
      end
  end
end
