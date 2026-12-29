# The themes and statements of a phase as a file, nil for an unknown format.
class EvaluationStatements::Export < ApplicationService
  CONTENT_TYPES = ProjektPhase::ClusteringExportService::CONTENT_TYPES

  def initialize(projekt_phase, file_format)
    @report = EvaluationStatements::Report.new(projekt_phase)
    @file_format = file_format
  end

  def call
    return unless CONTENT_TYPES.key?(@file_format)

    ProjektPhase::ClusteringExportService::Export.new(
      file_data, @report.filename(@file_format), CONTENT_TYPES.fetch(@file_format)
    )
  end

  private

    def file_data
      case @file_format
      when "csv" then CsvServices::EvaluationStatementsExporter.call(@report)
      when "pdf" then PdfServices::ClusteringExporter.new(@report).call.render
      when "odt" then OdtServices::ClusteringExporter.new(@report).call
      when "docx" then DocxServices::ClusteringExporter.new(@report).call
      end
    end
end
