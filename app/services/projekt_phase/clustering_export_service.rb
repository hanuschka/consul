class ProjektPhase::ClusteringExportService < ApplicationService
  CONTENT_TYPES = {
    "pdf" => "application/pdf",
    "docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    "odt" => "application/vnd.oasis.opendocument.text",
    "csv" => "text/csv"
  }.freeze

  Export = Struct.new(:data, :filename, :content_type)

  def initialize(projekt_phase, clustering_type, file_format)
    @projekt_phase = projekt_phase
    @clustering_type = clustering_type
    @file_format = file_format
  end

  def call
    if ProjektPhase::ClusteringReport::TYPES.exclude?(@clustering_type) || !CONTENT_TYPES.key?(@file_format)
      return
    end

    Export.new(file_data, report.filename(@file_format), CONTENT_TYPES.fetch(@file_format))
  end

  private

    def report
      @report ||= ProjektPhase::ClusteringReport.new(@projekt_phase, @clustering_type)
    end

    def file_data
      case @file_format
      when "csv"
        CsvServices::ClusteringExporter.call(report)
      when "pdf"
        PdfServices::ClusteringExporter.new(report).call.render
      when "odt"
        OdtServices::ClusteringExporter.new(report).call
      when "docx"
        DocxServices::ClusteringExporter.new(report).call
      end
    end
end
