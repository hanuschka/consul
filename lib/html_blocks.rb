module HtmlBlocks
  Heading = Struct.new(:text, :level)
  Paragraph = Struct.new(:text)
  List = Struct.new(:items)
  ListItem = Struct.new(:marker, :text, :depth) do
    def label
      "#{marker} #{text}"
    end
  end
  Table = Struct.new(:rows)
  TableRow = Struct.new(:cells, :header) do
    def text
      cells.join(TABLE_CELL_SEPARATOR)
    end
  end

  TABLE_CELL_SEPARATOR = " | ".freeze
  BULLET = "•".freeze
  NBSP = "\u00A0".freeze
  HEADINGS = %w[h1 h2 h3 h4 h5 h6].freeze
  LISTS = %w[ul ol].freeze
  SKIPPED_ELEMENTS = %w[script style template noscript head title meta link].freeze
  BLOCK_ELEMENTS = %w[
    address article aside blockquote details dd div dl dt figcaption figure
    footer h1 h2 h3 h4 h5 h6 header hr li main nav ol p pre section summary
    table tbody td tfoot th thead tr ul
  ].freeze
  TABLE_ROWS_XPATH = "./tr | ./thead/tr | ./tbody/tr | ./tfoot/tr".freeze

  class << self
    def parse(html)
      return [] if html.blank?

      blocks_from(Nokogiri::HTML::DocumentFragment.parse(html.to_s).children)
    end

    private

      def blocks_from(nodes)
        blocks = []
        inline_run = []

        nodes.each do |node|
          next if ignored?(node)

          if inline?(node)
            inline_run << node
          else
            blocks.concat(paragraph_from(inline_run))
            inline_run = []
            blocks.concat(blocks_for(node))
          end
        end

        blocks.concat(paragraph_from(inline_run))
      end

      def blocks_for(node)
        case node.name
        when *HEADINGS
          heading_from(node)
        when "pre"
          preformatted_from(node)
        when *LISTS
          list_from(list_items(node, 0))
        when "li"
          list_from(list_item_entries(node, BULLET, 0))
        when "table"
          table_from(node)
        else
          if block_children?(node)
            blocks_from(node.children)
          else
            paragraph_from([node])
          end
        end
      end

      def heading_from(node)
        text = text_of(node.children).tr("\n", " ")
        return [] if text.empty?

        [Heading.new(text, node.name.delete("h").to_i)]
      end

      def paragraph_from(nodes)
        text = text_of(nodes)
        return [] if text.empty?

        [Paragraph.new(text)]
      end

      def preformatted_from(node)
        text = node.text.tr(NBSP, " ").split("\n").map(&:strip).reject(&:empty?).join("\n")
        return [] if text.empty?

        [Paragraph.new(text)]
      end

      def list_from(items)
        return [] if items.empty?

        [List.new(items)]
      end

      def list_items(list, depth)
        number = Integer(list["start"].to_s, exception: false) || 1

        list.element_children.flat_map do |child|
          if child.name == "li"
            marker = list.name == "ol" ? "#{number}." : BULLET
            number += 1

            list_item_entries(child, marker, depth)
          elsif LISTS.include?(child.name)
            list_items(child, depth + 1)
          else
            []
          end
        end
      end

      def list_item_entries(item, marker, depth)
        nested_lists, content = item.children.partition { LISTS.include?(it.name) }
        text = text_of(content)
        entries = text.empty? ? [] : [ListItem.new(marker, text, depth)]

        entries + nested_lists.flat_map { list_items(it, depth + 1) }
      end

      def table_from(table)
        rows = table.xpath(TABLE_ROWS_XPATH).filter_map { table_row(it) }
        return [] if rows.empty?

        [Table.new(rows)]
      end

      def table_row(row)
        cells = row.xpath("./th | ./td").map { text_of(it.children).tr("\n", " ") }
        return if cells.all?(&:empty?)

        header = row.parent.name == "thead" || row.xpath("./td").empty?

        TableRow.new(cells, header)
      end

      def text_of(nodes)
        nodes
          .map { raw_text(it) }
          .join
          .split("\n")
          .map { it.squeeze(" ").strip }
          .reject(&:empty?)
          .join("\n")
      end

      def raw_text(node)
        if node.text?
          node.text.tr(NBSP, " ").gsub(/\s+/, " ")
        elsif node.name == "br"
          "\n"
        elsif ignored?(node)
          ""
        elsif BLOCK_ELEMENTS.include?(node.name)
          "\n#{inner_raw_text(node)}\n"
        else
          inner_raw_text(node)
        end
      end

      def inner_raw_text(node)
        node.children.map { raw_text(it) }.join
      end

      def ignored?(node)
        return false if node.text?

        !node.element? || SKIPPED_ELEMENTS.include?(node.name)
      end

      def inline?(node)
        node.text? || (BLOCK_ELEMENTS.exclude?(node.name) && !block_children?(node))
      end

      def block_children?(node)
        node.element_children.any? { BLOCK_ELEMENTS.include?(it.name) }
      end
  end
end
