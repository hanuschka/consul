class PdfServices::HtmlContentRenderer
  include PdfServices::Fonts

  TEXT_SIZE = 10
  HEADING_SIZE = 12
  LIST_INDENT = 12
  BLOCK_GAP = 5
  HEADING_GAP = 10

  def initialize(pdf)
    @pdf = pdf
  end

  def render(html)
    HtmlBlocks.parse(html).each { render_block(it) }
  end

  private

    def render_block(block)
      case block
      when HtmlBlocks::Heading
        render_heading(block)
      when HtmlBlocks::Paragraph
        render_paragraph(block)
      when HtmlBlocks::List
        render_list(block)
      when HtmlBlocks::Table
        render_table(block)
      end
    end

    def render_heading(heading)
      @pdf.move_down HEADING_GAP
      @pdf.text printable(@pdf, heading.text), size: HEADING_SIZE, style: :bold
      @pdf.move_down BLOCK_GAP
    end

    def render_paragraph(paragraph)
      @pdf.text printable(@pdf, paragraph.text), size: TEXT_SIZE
      @pdf.move_down BLOCK_GAP
    end

    def render_list(list)
      list.items.each do |item|
        @pdf.indent(item.depth * LIST_INDENT) do
          @pdf.text printable(@pdf, item.label), size: TEXT_SIZE
        end
      end

      @pdf.move_down BLOCK_GAP
    end

    def render_table(table)
      table.rows.each do |row|
        style = row.header ? :bold : :normal

        @pdf.text printable(@pdf, row.text), size: TEXT_SIZE, style: style
      end

      @pdf.move_down BLOCK_GAP
    end
end
