module PdfServices
  class DeficiencyReportManagementReportExporter < PdfServices::BaseService
    SCOPE = "adm.deficiency_reports.management_reports".freeze
    WARNING_COLOR = "b91c1c".freeze
    PAGE_MARGIN_TOP = 36
    SECTION_MIN_HEIGHT = 90
    TILE_HEIGHT = 62
    TILE_GAP = 8
    BAR_LABEL_WIDTH = 190
    BAR_VALUE_WIDTH = 36
    BAR_HEIGHT = 7
    BAR_ROW_HEIGHT = 17
    NOTABLE_VALUE_WIDTH = 170

    def initialize(management_report, host)
      @management_report = management_report
      @host = host
    end

    def call
      Prawn::Document.new(page_size: "A4", margin: [0, 18, 52, 18]) do |pdf|
        setup_fonts(pdf)
        render_header_banner(pdf, title_text: I18n.t("#{SCOPE}.show.title", name: @management_report.profile_name))
        # The banner needs the first page without a top margin, the following pages get one.
        pdf.page.margins[:top] = PAGE_MARGIN_TOP

        pdf.indent(24, 24) do
          render_meta_card(pdf, meta_rows)
          pdf.text I18n.t("#{SCOPE}.show.ai_notice"), size: 9, color: COLORS[:secondary], leading: 2
          pdf.move_down 14

          render_key_figures(pdf)
          @management_report.building_blocks.each { |building_block| render_section(pdf, building_block) }
        end
        render_page_footer(pdf)
      end
    end

    private

      def meta_rows
        [
          [I18n.t("#{SCOPE}.show.period"), @management_report.period_text],
          [I18n.t("#{SCOPE}.show.generated_at"),
           I18n.l(@management_report.generated_at || Time.current, format: :short)]
        ]
      end

      def render_key_figures(pdf)
        figures = @management_report.key_figures
        return if figures.empty?

        width = (pdf.bounds.width - TILE_GAP * (figures.size - 1)) / figures.size
        top = pdf.cursor

        figures.each_with_index do |figure, index|
          render_tile(pdf, figure, [index * (width + TILE_GAP), top], width)
        end

        pdf.move_cursor_to top - TILE_HEIGHT - 20
      end

      def render_tile(pdf, figure, position, width)
        left, top = position
        color = figure[:warning] ? WARNING_COLOR : COLORS[:accent]

        pdf.fill_color COLORS[:card_bg]
        pdf.fill_rounded_rectangle [left, top], width, TILE_HEIGHT, 4
        pdf.fill_color color
        pdf.fill_rectangle [left, top - 6], 3, TILE_HEIGHT - 12

        pdf.text_box figure[:value].to_s, at: [left + 12, top - 8], width: width - 18, height: 24,
                                          size: 18, style: :bold
        pdf.fill_color COLORS[:secondary]
        pdf.text_box figure[:label], at: [left + 12, top - 32], width: width - 18, height: 12,
                                     size: 8, overflow: :shrink_to_fit
        if figure[:change]
          pdf.text_box figure[:change], at: [left + 12, top - 44], width: width - 18, height: 12,
                                        size: 7.5, overflow: :shrink_to_fit
        end
        pdf.fill_color COLORS[:primary]
      end

      def render_section(pdf, building_block)
        pdf.start_new_page if pdf.cursor < SECTION_MIN_HEIGHT

        pdf.text I18n.t("#{SCOPE}.sections.#{building_block}"),
                 size: 12, style: :bold, color: COLORS[:accent]
        pdf.move_down 6

        if building_block.in?(DeficiencyReport::ManagementReport::DISTRIBUTION_BLOCKS)
          render_bars(pdf, @management_report.bar_rows(building_block))
        elsif building_block == "notable_items"
          render_notable_items(pdf, @management_report.figure_rows(building_block))
        end

        render_statements(pdf, building_block)
        pdf.move_down 12
      end

      def render_bars(pdf, rows)
        return if rows.empty?

        rows.each { |row| render_bar(pdf, row) }
        pdf.move_down 6
      end

      def render_bar(pdf, row)
        pdf.start_new_page if pdf.cursor < BAR_ROW_HEIGHT

        top = pdf.cursor
        track_width = pdf.bounds.width - BAR_LABEL_WIDTH - BAR_VALUE_WIDTH

        pdf.text_box row[:label].to_s, at: [0, top], width: BAR_LABEL_WIDTH - 10, height: BAR_ROW_HEIGHT - 4,
                                       size: 10, overflow: :shrink_to_fit
        pdf.fill_color COLORS[:header_bg]
        pdf.fill_rounded_rectangle [BAR_LABEL_WIDTH, top - 2], track_width, BAR_HEIGHT, 3
        if row[:percent].positive?
          bar_width = [track_width * row[:percent] / 100.0, 6].max
          pdf.fill_color COLORS[:accent]
          pdf.fill_rounded_rectangle [BAR_LABEL_WIDTH, top - 2], bar_width, BAR_HEIGHT, 3
        end
        pdf.fill_color COLORS[:primary]
        pdf.text_box row[:value].to_s, at: [pdf.bounds.width - BAR_VALUE_WIDTH, top], width: BAR_VALUE_WIDTH,
                                       height: BAR_ROW_HEIGHT - 4, size: 10, style: :bold, align: :right

        pdf.move_cursor_to top - BAR_ROW_HEIGHT
      end

      def render_notable_items(pdf, rows)
        return if rows.empty?

        title_width = pdf.bounds.width - NOTABLE_VALUE_WIDTH
        rows.each { |row| render_notable_item(pdf, row, title_width) }
        pdf.move_down 6
      end

      def render_notable_item(pdf, row, title_width)
        title_text = "#{report_link(row[:report_id])}  #{escape(row[:label])}"
        title = Prawn::Text::Formatted::Parser.format(title_text)
        height = pdf.height_of_formatted(title, size: 10, width: title_width)
        pdf.start_new_page if height > pdf.cursor

        top = pdf.cursor
        pdf.formatted_text_box title, at: [0, top], width: title_width, size: 10
        pdf.fill_color COLORS[:secondary]
        pdf.text_box row[:value], at: [title_width, top], width: NOTABLE_VALUE_WIDTH, size: 9, align: :right
        pdf.fill_color COLORS[:primary]
        pdf.move_cursor_to top - height - 5
      end

      def render_statements(pdf, building_block)
        statements = @management_report.statements_for(building_block)

        if statements.empty?
          pdf.text I18n.t("#{SCOPE}.show.no_statements"), size: 10, color: COLORS[:secondary]
        end

        statements.each { |statement| render_statement(pdf, statement) }
      end

      # The accent line on the left marks the text as a statement. It needs the
      # height of the text, so a statement is never split between two pages.
      def render_statement(pdf, statement)
        text = [escape(statement["text"]), report_links(statement["report_ids"])].compact_blank.join("\n")
        fragments = Prawn::Text::Formatted::Parser.format(text)
        height = pdf.height_of_formatted(fragments, size: 10, leading: 3, width: pdf.bounds.width - 12)
        pdf.start_new_page if height > pdf.cursor

        pdf.fill_color COLORS[:border]
        pdf.fill_rectangle [0, pdf.cursor], 2, height - 2
        pdf.fill_color COLORS[:primary]
        pdf.indent(12) { pdf.formatted_text fragments, size: 10, leading: 3 }
        pdf.move_down 7
      end

      def report_links(report_ids)
        return if report_ids.blank?

        "<font size='8'>#{report_ids.map { |id| report_link(id) }.join("   ")}</font>"
      end

      def report_link(id)
        url = adm_deficiency_reports_deficiency_report_url(id, host: @host)

        "<color rgb='#{COLORS[:accent]}'><link href='#{url}'><u>##{id}</u></link></color>"
      end

      def render_page_footer(pdf)
        pdf.repeat(:all) do
          pdf.canvas do
            pdf.stroke_color COLORS[:border]
            pdf.stroke_horizontal_line 42, pdf.bounds.right - 42, at: 38
          end
        end
        pdf.number_pages "<page> / <total>", at: [pdf.bounds.right - 124, -20], width: 100, align: :right,
                                             size: 8, color: COLORS[:secondary]
      end

      def escape(text)
        text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
      end
  end
end
