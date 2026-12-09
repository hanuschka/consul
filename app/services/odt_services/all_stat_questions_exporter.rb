module OdtServices
  class AllStatQuestionsExporter
    def initialize(projekt_phase)
      @projekt_phase = projekt_phase
    end

    def call
      OdtServices::MarkdownToOdt.call(generate_text_content)
    end

    private

      def generate_text_content
        lines = []
        title = I18n.t('custom.participation_stats.ai_question.pdf_all_questions_title')
        lines << "## #{title}"
        lines << ""
        lines << metadata
        lines << ""
        lines << "---"
        lines << ""

        stat_questions = @projekt_phase.stat_questions.answered.by_newest

        if stat_questions.any?
          stat_questions.each_with_index do |question, index|
            lines << question_content(question, index)
            lines << ""
            lines << "---"
            lines << ""
          end
        else
          lines << I18n.t('custom.participation_stats.ai_question.pdf_no_questions')
        end

        lines.join("\n")
      end

      def metadata
        projekt = @projekt_phase.projekt
        [
          "#{I18n.t('custom.participation_stats.ai_question.pdf_projekt')}: #{escape(projekt.title)}",
          "#{I18n.t('custom.participation_stats.ai_question.pdf_phase')}: #{escape(@projekt_phase.title)}",
          "#{I18n.t('custom.participation_stats.ai_question.pdf_exported_at')}: #{Time.current.strftime('%d.%m.%Y %H:%M')}"
        ].join("  \n")
      end

      def question_content(question, index)
        lines = []
        lines << "### #{I18n.t('custom.participation_stats.ai_question.pdf_question')} #{index + 1}"
        lines << ""
        lines << escape(question.question)
        lines << ""
        lines << "**#{I18n.t('custom.participation_stats.ai_question.pdf_answer')}:**"
        lines << ""
        lines << OdtServices::HtmlContentMarkdown.call(question.answer.to_s)
        lines << ""
        lines << "_#{I18n.t('custom.participation_stats.ai_question.pdf_date')}: #{question.created_at.strftime('%d.%m.%Y %H:%M')}_"
        lines.join("\n")
      end

      def escape(text)
        OdtServices::HtmlContentMarkdown.escape(text)
      end
  end
end
