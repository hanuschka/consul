class OdtServices::HtmlContentMarkdown < ApplicationService
  ASCII_PUNCTUATION = /[!-\/:-@\[-`{-~]/
  NESTED_LIST_INDENT = "    ".freeze
  BULLET_MARKER = "-".freeze
  HARD_LINE_BREAK = "\\\n".freeze
  BLOCK_SEPARATOR = "\n\n".freeze

  def self.escape(text)
    text.to_s.gsub(ASCII_PUNCTUATION) { "\\#{it}" }
  end

  def initialize(html)
    @html = html
  end

  def call
    HtmlBlocks.parse(@html).map { markdown_for(it) }.join(BLOCK_SEPARATOR)
  end

  private

    def markdown_for(block)
      case block
      when HtmlBlocks::Heading
        "**#{escape_lines(block.text)}**"
      when HtmlBlocks::Paragraph
        escape_lines(block.text)
      when HtmlBlocks::List
        block.items.map { list_item(it) }.join("\n")
      when HtmlBlocks::Table
        block.rows.map { table_row(it) }.join(BLOCK_SEPARATOR)
      end
    end

    def list_item(item)
      marker = item.marker == HtmlBlocks::BULLET ? BULLET_MARKER : item.marker

      "#{NESTED_LIST_INDENT * item.depth}#{marker} #{self.class.escape(item.text.tr("\n", " "))}"
    end

    def table_row(row)
      text = self.class.escape(row.text)

      row.header ? "**#{text}**" : text
    end

    def escape_lines(text)
      text.split("\n").map { self.class.escape(it) }.join(HARD_LINE_BREAK)
    end
end
