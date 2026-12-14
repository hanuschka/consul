module CsvServices
  class ClusteringExporter < CsvServices::BaseService
    require "csv"

    def initialize(report)
      @report = report
    end

    def call
      CSV.generate(headers: true, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << headers
        rows.each { csv << it }
      end
    end

    private

      def headers
        [
          I18n.t("custom.ai_stats.clustering_export.category"),
          I18n.t("custom.ai_stats.clustering_export.subcategory"),
          I18n.t("custom.ai_stats.clustering_export.resource_id"),
          I18n.t("custom.ai_stats.clustering_export.resource_title"),
          I18n.t("custom.ai_stats.clustering_export.resource_url")
        ]
      end

      def rows
        @report.categories.flat_map do |category|
          category.subcategories.flat_map do |subcategory|
            subcategory.resources.map do |resource|
              [
                sanitize_for_csv(category.name),
                sanitize_for_csv(subcategory.name),
                resource.id,
                sanitize_for_csv(resource.title),
                resource.url
              ]
            end
          end
        end
      end
  end
end
