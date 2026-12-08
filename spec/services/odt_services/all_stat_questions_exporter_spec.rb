require "rails_helper"

describe OdtServices::AllStatQuestionsExporter do
  let(:projekt) { create(:projekt, name: "Playground") }
  let(:phase) { create(:proposal_phase, projekt: projekt, phase_tab_name: "Collecting ideas") }

  before do
    create(
      :projekt_phase_stat_question,
      projekt_phase: phase,
      question: "Did @user mention $5?",
      answer: "<p>Ask @user about $5.</p><ol><li>First step<ul><li>Nested point</li></ul></li></ol>" \
              "<table><tr><th>Topic</th><th>Votes</th></tr><tr><td>Parks</td><td>12</td></tr></table>"
    )
  end

  it "writes each answer with its lists and tables and keeps markdown characters literal" do
    odt = described_class.new(phase).call
    xml = Zip::File.open_buffer(odt).read("content.xml").force_encoding("UTF-8")

    expect(xml).to include("Playground", "Collecting ideas", "Did @user mention $5?", "Ask @user about $5.")
    expect(xml).to include("First step", "Nested point", "Topic | Votes", "Parks | 12")
    expect(xml).to match(%r{<text:list [^>]*>\s*<text:list-item>\s*<text:p[^>]*>First step})
    expect(xml.scan("Nested point").size).to eq 1
    expect(xml).not_to include("\\")
  end
end
