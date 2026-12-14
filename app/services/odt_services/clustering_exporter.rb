module OdtServices
  class ClusteringExporter
    BLOCK_SEPARATOR = "\n\n".freeze
    HORIZONTAL_RULE = "---".freeze

    def initialize(report)
      @report = report
    end

    def call
      OdtServices::MarkdownToOdt.call(markdown)
    end

    private

      def markdown
        [
          "## #{escape(@report.title)}",
          metadata,
          HORIZONTAL_RULE,
          summary,
          HORIZONTAL_RULE,
          *@report.categories.each_with_index.map { |category, index| category_markdown(category, index) }
        ].join(BLOCK_SEPARATOR)
      end

      def metadata
        projekt_phase = @report.projekt_phase

        [
          "#{I18n.t("custom.ai_stats.clustering_export.pdf_projekt")}: #{escape(projekt_phase.projekt.title)}",
          "#{I18n.t("custom.ai_stats.clustering_export.pdf_phase")}: #{escape(projekt_phase.title)}",
          "#{I18n.t("custom.ai_stats.clustering_export.pdf_exported")}: #{Time.current.strftime("%d.%m.%Y %H:%M")}"
        ].join("\\\n")
      end

      def summary
        "**#{@report.categories.size}** #{I18n.t("custom.ai_stats.topic_clustering.category_groups")}    " \
          "**#{@report.resources_count}** #{I18n.t("custom.ai_stats.topic_clustering.resources")}"
      end

      def category_markdown(category, index)
        [
          "## #{index + 1}. #{escape(category.name)}",
          category.counts_label,
          *category.subcategories.map { subcategory_markdown(it) }
        ].join(BLOCK_SEPARATOR)
      end

      def subcategory_markdown(subcategory)
        [
          "### #{escape(subcategory.name)} (#{subcategory.resources_count})",
          *subcategory.resources.map { resource_markdown(it) }
        ].join(BLOCK_SEPARATOR)
      end

      def resource_markdown(resource)
        title = "**#{escape(resource.title)}**"
        return title if resource.url.blank?

        "#{title}\\\n<#{resource.url}>"
      end

      def escape(text)
        OdtServices::HtmlContentMarkdown.escape(text)
      end
  end
end
