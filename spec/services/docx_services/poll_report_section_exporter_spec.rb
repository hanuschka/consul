require "rails_helper"

describe DocxServices::PollReportSectionExporter do
  let(:poll) { create(:voting_phase).poll }
  let(:report) { { "title" => "Bericht → Отчёт 😀", "content" => "<p>Pfeil → Кириллица „Grüße“ ß 😀</p>" } }

  def document_xml(docx)
    Zip::File.open_buffer(docx).read("word/document.xml").force_encoding("UTF-8")
  end

  it "writes arrows, Cyrillic, German typography and emoji into the document" do
    xml = document_xml(described_class.new(poll, report).call)

    expect(xml).to include "Bericht → Отчёт 😀"
    expect(xml).to include "Pfeil → Кириллица „Grüße“ ß 😀"
  end

  it "writes numbered lists, nested lists and tables of the content" do
    html = "<ol><li>First step<ul><li>Nested point</li></ul></li><li>Second step</li></ol>" \
           "<table><thead><tr><th>Topic</th><th>Votes</th></tr></thead>" \
           "<tbody><tr><td>Parks</td><td>12</td></tr></tbody></table>"

    xml = document_xml(described_class.new(poll, { "title" => "Section", "content" => html }).call)

    expect(xml).to include("1. First step", "\u00A0\u00A0\u00A0\u00A0• Nested point", "2. Second step")
    expect(xml).to include("Topic | Votes", "Parks | 12")
    expect(xml.scan("Nested point").size).to eq 1
  end
end
