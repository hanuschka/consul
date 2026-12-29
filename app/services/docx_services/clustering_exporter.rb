module DocxServices
  class ClusteringExporter
    def initialize(report)
      @report = report
    end

    def call
      @document = DocxServices::TemplateDocument.new
      build_document

      @document.to_bytes
    end

    private

      def build_document
        projekt_phase = @report.projekt_phase

        @document.add_heading(@report.title, 1)
        @document.add_horizontal_line

        @document.add_paragraph(
          "#{I18n.t("custom.ai_stats.clustering_export.pdf_projekt")}: #{projekt_phase.projekt.title}"
        )
        @document.add_paragraph("#{I18n.t("custom.ai_stats.clustering_export.pdf_phase")}: #{projekt_phase.title}")
        @document.add_paragraph(
          "#{I18n.t("custom.ai_stats.clustering_export.pdf_exported")}: #{Time.current.strftime("%d.%m.%Y %H:%M")}"
        )
        @document.add_horizontal_line

        @document.add_paragraph(summary, :bold)
        @document.add_horizontal_line

        @report.categories.each_with_index do |category, index|
          add_category(category, index)
        end
      end

      def summary
        @report.summary.map { |number, label| "#{number} #{label}" }.join("    ")
      end

      def add_category(category, index)
        @document.add_heading("#{index + 1}. #{category.name}", 2)
        @document.add_paragraph(category.counts_label)
        category.notes.each { @document.add_paragraph(it) }

        category.subcategories.each do |subcategory|
          add_subcategory(subcategory)
        end
      end

      def add_subcategory(subcategory)
        @document.add_heading("#{subcategory.name} (#{subcategory.resources_count})", 3)

        subcategory.resources.each do |resource|
          add_resource(resource)
        end
      end

      def add_resource(resource)
        @document.add_paragraph(resource.title, :bold)
        @document.add_paragraph(resource.quote) if resource.quote.present?

        if resource.url.present?
          @document.add_link(resource.url, resource.url)
        end

        if resource.author_url.present?
          @document.add_link(resource.author_url, resource.author_name.presence || resource.author_url)
        end
      end
  end
end
