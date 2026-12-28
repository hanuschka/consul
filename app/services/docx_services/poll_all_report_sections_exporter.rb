module DocxServices
  class PollAllReportSectionsExporter
    def initialize(poll, reports)
      @poll = poll
      @reports = reports
    end

    def call
      @document = DocxServices::TemplateDocument.new
      build_document

      @document.to_bytes
    end

    private

      def build_document
        @document.add_heading(I18n.t("custom.polls.report.title"), 1)
        @document.add_horizontal_line

        @document.add_paragraph("#{I18n.t("activerecord.models.poll.one")}: #{@poll.name}")
        @document.add_paragraph(
          "#{I18n.t("custom.participation_stats.ai_question.pdf_date")}: " \
          "#{Time.zone.now.strftime("%d.%m.%Y %H:%M")}"
        )
        @document.add_horizontal_line

        add_reports
      end

      def add_reports
        @reports.each_with_index do |report, index|
          @document.add_paragraph("")
          @document.add_heading(report["title"], 2)
          @document.add_paragraph("")

          @document.add_html(report["content"].to_s)

          if index < @reports.size - 1
            @document.add_horizontal_line
          end
        end
      end
  end
end
