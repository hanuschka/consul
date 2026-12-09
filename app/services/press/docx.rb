require "stringio"

# A press text of the tab „Presse & Veröffentlichung“ as a minimal Word
# document: a bold 14 pt heading naming the kind of text and the project, then
# the text, a paragraph per block between blank lines, single line breaks
# kept. Plain WordprocessingML zipped with rubyzip, built like the platform's
# publication_docx.rb: the package parts Word needs ([Content_Types].xml, the
# relationships, the document) and a style part with the defaults (Arial
# 11 pt, German, A4).
module Press::Docx
  CONTENT_TYPE = "application/vnd.openxmlformats-officedocument.wordprocessingml.document".freeze
  HEADINGS = {
    "press_release" => "Pressemitteilung", "amtsblatt" => "Text fürs Amtsblatt", "social_post" => "Social-Media-Post"
  }.freeze
  # Characters XML 1.0 does not allow (control characters but tab and line breaks).
  INVALID_XML = /[\u0000-\u0008\u000B\u000C\u000E-\u001F￾￿]/

  W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
  RELATIONSHIPS = "http://schemas.openxmlformats.org/package/2006/relationships".freeze
  OFFICE_RELATIONSHIPS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships".freeze
  XML_DECLARATION = %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n).freeze

  CONTENT_TYPES = <<~XML.freeze
    #{XML_DECLARATION}<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml" ContentType="application/xml"/>
    <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
    </Types>
  XML

  PACKAGE_RELS = <<~XML.freeze
    #{XML_DECLARATION}<Relationships xmlns="#{RELATIONSHIPS}">
    <Relationship Id="rId1" Type="#{OFFICE_RELATIONSHIPS}/officeDocument" Target="word/document.xml"/>
    </Relationships>
  XML

  DOCUMENT_RELS = <<~XML.freeze
    #{XML_DECLARATION}<Relationships xmlns="#{RELATIONSHIPS}">
    <Relationship Id="rId1" Type="#{OFFICE_RELATIONSHIPS}/styles" Target="styles.xml"/>
    </Relationships>
  XML

  STYLES = <<~XML.freeze
    #{XML_DECLARATION}<w:styles xmlns:w="#{W}">
    <w:docDefaults>
    <w:rPrDefault><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:eastAsia="Arial" w:cs="Arial"/><w:sz w:val="22"/><w:szCs w:val="22"/><w:lang w:val="de-DE"/></w:rPr></w:rPrDefault>
    <w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault>
    </w:docDefaults>
    <w:style w:type="paragraph" w:default="1" w:styleId="Standard"><w:name w:val="Normal"/></w:style>
    </w:styles>
  XML

  # A4 portrait with 2.5 cm margins (2 cm at the bottom), in twentieths of a point.
  SECTION = '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>' \
            '<w:pgMar w:top="1417" w:right="1417" w:bottom="1134" w:left="1417" w:header="708" w:footer="708" w:gutter="0"/>' \
            "</w:sectPr>".freeze

  module_function

  # The .docx file's bytes. kind: press_release, amtsblatt or social_post
  # (KeyError for any other).
  def call(kind:, projekt:, text:)
    heading = "#{HEADINGS.fetch(kind.to_s)} – #{Press::Graphics.title_for(projekt)}"

    buffer = Zip::OutputStream.write_buffer(StringIO.new) do |zip|
      { "[Content_Types].xml" => CONTENT_TYPES, "_rels/.rels" => PACKAGE_RELS,
        "word/_rels/document.xml.rels" => DOCUMENT_RELS, "word/styles.xml" => STYLES,
        "word/document.xml" => document(heading, text) }.each do |name, xml|
        zip.put_next_entry(name)
        zip.write(xml)
      end
    end

    buffer.string
  end

  def document(heading, text)
    body = [heading_paragraph(heading), *paragraphs(text).map { |lines| paragraph(lines) }].join

    %(#{XML_DECLARATION}<w:document xmlns:w="#{W}"><w:body>#{body}#{SECTION}</w:body></w:document>)
  end

  # The text's blocks between blank lines, each as its lines.
  def paragraphs(text)
    text.to_s.scrub("").gsub(/\r\n?/, "\n").strip.split(/\n(?:[ \t]*\n)+/).map { |block| block.split("\n").map(&:rstrip) }
  end

  def heading_paragraph(heading)
    %(<w:p><w:pPr><w:spacing w:after="240"/></w:pPr><w:r><w:rPr><w:b/><w:bCs/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr>) +
      %(#{text_run(heading)}</w:r></w:p>)
  end

  # One paragraph: its lines in one run, a <w:br/> between them.
  def paragraph(lines)
    "<w:p><w:r>#{lines.map { |line| text_run(line) }.join('<w:br/>')}</w:r></w:p>"
  end

  def text_run(text)
    %(<w:t xml:space="preserve">#{escape(text)}</w:t>)
  end

  def escape(text)
    text.to_s.scrub("").gsub(INVALID_XML, "").encode(xml: :text)
  end
end
