module DocxServices
  class PollReportSectionExporter
    def initialize(poll, report)
      @poll = poll
      @report = report
    end

    def call
      document = DocxServices::TemplateDocument.new

      document.add_heading(I18n.t("custom.polls.report.title"), 1)
      document.add_horizontal_line

      document.add_paragraph("#{I18n.t("activerecord.models.poll.one")}: #{@poll.name}")
      document.add_paragraph(
        "#{I18n.t("custom.participation_stats.ai_question.pdf_date")}: " \
        "#{Time.zone.now.strftime("%d.%m.%Y %H:%M")}"
      )
      document.add_horizontal_line

      document.add_paragraph("")
      document.add_heading(@report["title"], 2)
      document.add_paragraph("")

      document.add_html(@report["content"].to_s)

      document.to_bytes
    end
  end
end
