module PdfServices
  class PollAllReportSectionsExporter
    include PdfServices::Fonts

    def initialize(poll, reports)
      @poll = poll
      @reports = reports
    end

    def call
      Prawn::Document.new(page_size: "A4", margin: 45) do |pdf|
        setup_fonts(pdf)

        pdf.text I18n.t("custom.polls.report.title"), size: 20, style: :bold
        pdf.move_down 10

        pdf.formatted_text [
          { text: "#{I18n.t('activerecord.models.poll.one')}: ", styles: [:bold], size: 10 },
          { text: printable(pdf, @poll.name), size: 10 }
        ]
        pdf.move_down 4

        pdf.formatted_text [
          { text: "#{I18n.t('custom.participation_stats.ai_question.pdf_date')}: ", styles: [:bold], size: 10 },
          { text: Time.zone.now.strftime("%d %b %Y %H:%M"), size: 10 }
        ]
        pdf.move_down 20

        @reports.each_with_index do |report, index|
          pdf.start_new_page if index > 0

          pdf.text printable(pdf, report["title"]), size: 14, style: :bold
          pdf.move_down 10
          PdfServices::HtmlContentRenderer.new(pdf).render(report["content"].to_s)
        end
      end
    end
  end
end
