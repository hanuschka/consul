class DocxServices::TemplateDocument
  TEMPLATE_PATH = Rails.root.join("lib/templates/clustering_export_template.docx").freeze
  TEMPLATE_KEYS = %i[heading1 heading2 heading3 normal bold indent line].freeze
  LIST_INDENT = ("\u00A0" * 4).freeze
  RELATIONSHIPS_PATH = "word/_rels/document.xml.rels".freeze
  RELATIONSHIPS_NAMESPACE = "http://schemas.openxmlformats.org/officeDocument/2006/relationships".freeze
  HYPERLINK_TYPE = "#{RELATIONSHIPS_NAMESPACE}/hyperlink".freeze
  LINK_COLOR = "0563C1".freeze

  def initialize
    @document = Docx::Document.new(StringIO.new(File.binread(TEMPLATE_PATH)))
    template_nodes = @document.paragraphs.first(TEMPLATE_KEYS.size).map(&:node)
    @templates = TEMPLATE_KEYS.zip(template_nodes).to_h
    @link_count = 0

    @body = @document.doc.at_xpath("//w:body")
    @body.children.remove
  end

  def add_heading(text, level)
    add_from_template(:"heading#{level}", text)
  end

  def add_paragraph(text, style = :normal)
    add_from_template(style, text)
  end

  def add_horizontal_line
    @body.add_child(@templates.fetch(:line).dup)
  end

  def add_html(html)
    HtmlBlocks.parse(html).each { add_block(it) }
  end

  def add_link(url, text)
    paragraph = @templates.fetch(:indent).dup
    paragraph.xpath(".//w:r").remove
    paragraph.add_child(hyperlink_node(add_relationship(url), text))

    @body.add_child(paragraph)
  end

  def to_bytes
    if @relationships
      @document.replace_entry(RELATIONSHIPS_PATH, @relationships.to_xml)
    end

    @document.stream.string
  end

  private

    def add_relationship(url)
      @link_count += 1
      id = "rIdLink#{@link_count}"

      relationships.root.add_child(
        relationships.create_element(
          "Relationship",
          "Id" => id,
          "Type" => HYPERLINK_TYPE,
          "Target" => url,
          "TargetMode" => "External"
        )
      )

      id
    end

    def relationships
      @relationships ||= begin
        @document.doc.root.add_namespace_definition("r", RELATIONSHIPS_NAMESPACE)

        Nokogiri::XML(@document.zip.read(RELATIONSHIPS_PATH))
      end
    end

    def hyperlink_node(relationship_id, text)
      xml = @document.doc
      hyperlink = xml.create_element("w:hyperlink")
      hyperlink["r:id"] = relationship_id

      run = hyperlink.add_child(xml.create_element("w:r"))
      run_properties = run.add_child(xml.create_element("w:rPr"))
      run_properties.add_child(xml.create_element("w:rStyle", "w:val" => "Hyperlink"))
      run_properties.add_child(xml.create_element("w:color", "w:val" => LINK_COLOR))
      run_properties.add_child(xml.create_element("w:u", "w:val" => "single"))
      run.add_child(xml.create_element("w:t", text, "xml:space" => "preserve"))

      hyperlink
    end

    def add_block(block)
      case block
      when HtmlBlocks::Heading
        add_paragraph(block.text, :bold)
      when HtmlBlocks::Paragraph
        block.text.split("\n").each { add_paragraph(it) }
      when HtmlBlocks::List
        block.items.each { add_list_item(it) }
      when HtmlBlocks::Table
        block.rows.each { add_table_row(it) }
      end
    end

    def add_list_item(item)
      add_paragraph("#{LIST_INDENT * item.depth}#{item.label}", :indent)
    end

    def add_table_row(row)
      style = row.header ? :bold : :normal

      add_paragraph(row.text, style)
    end

    def add_from_template(key, text)
      paragraph = @templates.fetch(key).dup
      text_node = paragraph.at_xpath(".//w:t")
      first_line, *other_lines = text.split("\n")
      text_node.content = first_line.to_s

      other_lines.each do |line|
        text_node = text_node.add_next_sibling(line_break_node).add_next_sibling(line_text_node(line))
      end

      @body.add_child(paragraph)
    end

    def line_break_node
      @document.doc.create_element("w:br")
    end

    def line_text_node(text)
      @document.doc.create_element("w:t", text, "xml:space" => "preserve")
    end
end
