class Newsletters::PlainTextBody < ApplicationService
  LAYOUT_TABLE_ELEMENTS = "table, thead, tbody, tfoot, tr, td, th".freeze
  BLOCK_SEPARATOR = "\n\n".freeze
  NESTED_LIST_INDENT = "  ".freeze
  MAILTO_PREFIX = "mailto:".freeze

  def initialize(html)
    @html = html
  end

  def call
    return "" if @html.blank?

    HtmlBlocks.parse(text_friendly_html).map { text_for(it) }.join(BLOCK_SEPARATOR)
  end

  private

    def text_friendly_html
      fragment = Nokogiri::HTML::DocumentFragment.parse(@html.to_s)

      fragment.css("img").each { replace_with_text(it, it["alt"].to_s) }
      fragment.css("a[href]").each { replace_with_text(it, link_text(it)) }
      fragment.css(LAYOUT_TABLE_ELEMENTS).each { it.name = "div" }

      fragment.to_html
    end

    def replace_with_text(node, text)
      node.replace(Nokogiri::XML::Text.new(text, node.document))
    end

    def link_text(link)
      label = link.text.squish
      target = link["href"].to_s.strip.delete_prefix(MAILTO_PREFIX)

      if target.blank? || target.start_with?("#")
        label
      elsif label.blank? || label == target
        target
      else
        "#{label} (#{target})"
      end
    end

    def text_for(block)
      case block
      when HtmlBlocks::List
        block.items.map { "#{NESTED_LIST_INDENT * it.depth}#{it.label}" }.join("\n")
      when HtmlBlocks::Table
        block.rows.map(&:text).join("\n")
      else
        block.text
      end
    end
end
