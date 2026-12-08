require "rails_helper"

describe DocxServices::AllStatQuestionsExporter do
  let(:projekt) { create(:projekt, name: "Playground") }
  let(:phase) { create(:proposal_phase, projekt: projekt, phase_tab_name: "Collecting ideas") }

  before do
    create(
      :projekt_phase_stat_question,
      projekt_phase: phase,
      question: "How many proposals arrived?",
      answer: "<p>Forty proposals arrived.</p><ol><li>First step<ul><li>Nested point</li></ul></li></ol>" \
              "<table><tr><th>Topic</th><th>Votes</th></tr><tr><td>Parks</td><td>12</td></tr></table>"
    )
  end

  it "writes the projekt, the phase and each answer with its lists and tables" do
    docx = described_class.new(phase).call
    xml = Zip::File.open_buffer(docx).read("word/document.xml").force_encoding("UTF-8")

    expect(xml).to include("Playground", "Collecting ideas", "How many proposals arrived?")
    expect(xml).to include("Forty proposals arrived.", "1. First step", "• Nested point", "Topic | Votes", "Parks | 12")
    expect(xml.scan("Nested point").size).to eq 1
  end
end
