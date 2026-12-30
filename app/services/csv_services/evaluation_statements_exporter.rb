module CsvServices
  class EvaluationStatementsExporter < CsvServices::BaseService
    require "csv"

    COLUMNS = %w[theme kind label passage link].freeze

    def initialize(report)
      @report = report
    end

    def call
      CSV.generate(headers: true, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << COLUMNS.map { I18n.t("adm.projekts.evaluation_statements.report.columns.#{it}") }

        @report.rows.each do |theme_title, passage|
          csv << [
            sanitize_for_csv(theme_title),
            @report.kind_name(passage.statement),
            sanitize_for_csv(passage.statement.label),
            sanitize_for_csv(passage.quote.squish),
            @report.url_of(passage.contribution)
          ]
        end
      end
    end
  end
end
