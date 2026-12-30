module PdfServices
  class ClusteringExporter
    include PdfServices::Fonts

    def initialize(report)
      @report = report
    end

    def call
      Prawn::Document.new(page_size: "A4", margin: [40, 50, 40, 50]) do |pdf|
        setup_fonts(pdf)
        render_header(pdf)
        render_metadata(pdf)
        add_separator_line(pdf)
        render_summary(pdf)
        pdf.move_down 20
        render_categories(pdf)
        add_footer(pdf)
      end
    end

    private

      def render_header(pdf)
        pdf.text printable(pdf, @report.title), size: 24, style: :bold
        pdf.move_down 15
      end

      def render_metadata(pdf)
        projekt_phase = @report.projekt_phase

        render_metadata_row(pdf, I18n.t("custom.ai_stats.clustering_export.pdf_projekt"), projekt_phase.projekt.title)
        render_metadata_row(pdf, I18n.t("custom.ai_stats.clustering_export.pdf_phase"), projekt_phase.title)
        render_metadata_row(
          pdf,
          I18n.t("custom.ai_stats.clustering_export.pdf_exported"),
          Time.current.strftime("%d.%m.%Y %H:%M")
        )
        pdf.move_down 10
      end

      def render_metadata_row(pdf, label, value)
        pdf.formatted_text [
          { text: "#{label}: ", styles: [:bold], size: 11, color: "333333" },
          { text: printable(pdf, value), size: 11, color: "333333" }
        ]
        pdf.move_down 5
      end

      def add_separator_line(pdf)
        pdf.stroke_color "cccccc"
        pdf.stroke_horizontal_rule
        pdf.stroke_color "000000"
        pdf.move_down 15
      end

      def render_summary(pdf)
        pdf.fill_color "f5f5f5"
        pdf.fill_rectangle [0, pdf.cursor], pdf.bounds.width, 45
        pdf.fill_color "000000"

        pdf.move_down 12
        pdf.indent(15) do
          pdf.formatted_text(@report.summary.flat_map do |number, label|
            [
              { text: "#{number} ", size: 16, styles: [:bold], color: "1a5490" },
              { text: "#{label}    ", size: 11, color: "4a5568" }
            ]
          end)
        end
        pdf.move_down 12
      end

      def render_categories(pdf)
        @report.categories.each_with_index do |category, index|
          render_category(pdf, category, index)
        end
      end

      def render_category(pdf, category, index)
        if pdf.cursor < 100 && index > 0
          pdf.start_new_page
        end

        heading = [
          { text: "#{index + 1}. ", size: 16, styles: [:bold], color: "1a5490" },
          { text: printable(pdf, category.name), size: 16, styles: [:bold], color: "1a5490" }
        ]
        extra_lines = pdf.height_of_formatted(heading, width: pdf.bounds.width - 10) -
          pdf.height_of_formatted(heading.first(1))

        pdf.fill_color "e8f4f8"
        pdf.fill_rectangle [0, pdf.cursor], pdf.bounds.width, 45 + extra_lines
        pdf.fill_color "000000"

        pdf.move_down 8
        pdf.indent(10) do
          pdf.formatted_text heading
          pdf.move_down 3
          pdf.text category.counts_label, size: 10, color: "4a5568"
        end
        pdf.move_down 10
        render_notes(pdf, category.notes)

        category.subcategories.each do |subcategory|
          render_subcategory(pdf, subcategory)
        end

        pdf.move_down 15
      end

      def render_notes(pdf, notes)
        return if notes.empty?

        pdf.indent(10) do
          notes.each do |note|
            pdf.text printable(pdf, note), size: 11, color: "333333"
            pdf.move_down 8
          end
        end
      end

      def render_subcategory(pdf, subcategory)
        # Keeps the heading together with its first quote.
        pdf.start_new_page if subcategory.resources.first&.quote.present? && pdf.cursor < 100

        pdf.indent(10) do
          pdf.formatted_text [
            { text: printable(pdf, subcategory.name), size: 12, styles: [:bold], color: "333333" },
            { text: " (#{subcategory.resources_count})", size: 10, color: "999999" }
          ]
        end
        pdf.move_down 8

        subcategory.resources.each do |resource|
          render_resource(pdf, resource)
        end

        pdf.move_down 8
      end

      # A quote may run over several lines or pages, so it gets no box.
      def render_quoted_resource(pdf, resource)
        pdf.start_new_page if pdf.cursor < 50

        pdf.indent(25) do
          pdf.text printable(pdf, resource.title), size: 12, style: :bold, color: "333333"
          pdf.move_down 2
          pdf.text printable(pdf, resource.quote), size: 11, color: "333333"
          pdf.move_down 2
          pdf.formatted_text [{ text: resource.url, size: 10, link: resource.url, color: "2563eb" }]
        end
        pdf.move_down 10
      end

      def render_resource(pdf, resource)
        return render_quoted_resource(pdf, resource) if resource.quote.present?

        if pdf.cursor < 50
          pdf.start_new_page
        end

        pdf.indent(25) do
          pdf.fill_color "f9f9f9"
          box_height = resource.url.present? ? 47 : 35

          pdf.fill_rectangle [0, pdf.cursor], pdf.bounds.width - 25, box_height
          pdf.fill_color "000000"

          pdf.move_down 8
          pdf.indent(10) do
            pdf.text printable(pdf, resource.title), size: 12, style: :bold, color: "333333"
            pdf.move_down 3

            if resource.url.present?
              pdf.formatted_text [{ text: resource.url, size: 10, link: resource.url, color: "2563eb" }]
              pdf.move_down 3
            end
          end
          pdf.move_down 8
        end
        pdf.move_down 4
      end

      def add_footer(pdf)
        pdf.number_pages I18n.t("custom.ai_stats.clustering_export.pdf_page_number"),
          at: [pdf.bounds.right - 100, 0],
          align: :right,
          size: 9,
          color: "999999"
      end
  end
end
