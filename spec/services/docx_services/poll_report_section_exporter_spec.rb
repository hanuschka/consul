require "rails_helper"

describe DocxServices::PollReportSectionExporter do
  let(:poll) { create(:voting_phase).poll }
  let(:report) { { "title" => "Bericht → Отчёт 😀", "content" => "<p>Pfeil → Кириллица „Grüße“ ß 😀</p>" } }

  it "writes arrows, Cyrillic, German typography and emoji into the document" do
    docx = described_class.new(poll, report).call
    document_xml = Zip::File.open_buffer(docx).read("word/document.xml").force_encoding("UTF-8")

    expect(document_xml).to include "Bericht → Отчёт 😀"
    expect(document_xml).to include "Pfeil → Кириллица „Grüße“ ß 😀"
  end
end
