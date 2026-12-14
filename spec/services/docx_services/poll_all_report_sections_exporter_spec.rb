require "rails_helper"

describe DocxServices::PollAllReportSectionsExporter do
  let(:poll) { create(:voting_phase, projekt: create(:projekt, name: "Neighbourhood survey")).poll }
  let(:reports) do
    [
      { "title" => "Participation overview", "content" => "<p>Most votes came from the north.</p>" },
      { "title" => "Open answers",
        "content" => "<ol><li>First step<ul><li>Nested point</li></ul></li></ol>" \
                     "<table><tr><th>Topic</th><th>Votes</th></tr><tr><td>Parks</td><td>12</td></tr></table>" }
    ]
  end

  it "writes the poll and every report section with its lists and tables" do
    docx = described_class.new(poll, reports).call
    xml = Zip::File.open_buffer(docx).read("word/document.xml").force_encoding("UTF-8")

    expect(xml).to include("Neighbourhood survey", "Participation overview", "Most votes came from the north.")
    expect(xml).to include("Open answers", "1. First step", "• Nested point", "Topic | Votes", "Parks | 12")
    expect(xml.scan("Nested point").size).to eq 1
  end
end
