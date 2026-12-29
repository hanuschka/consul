require "rails_helper"

# Contributions the AI assigned to no topic: listed everywhere, not counted as
# a topic.
describe ProjektPhase::ClusteringReport do
  let(:phase) { create(:proposal_phase) }
  let(:assigned) { create(:proposal, projekt_phase: phase, title: "Mehr Bänke") }
  let(:left_out) { create(:proposal, projekt_phase: phase, title: "Zebrastreifen") }
  let(:topics) do
    [{ "name" => "Grün", "subtopics" => [{ "name" => "Sitzen", "resource_ids" => [assigned.id] }] },
     { "name" => "Nicht zugeordnet", "unassigned" => true,
       "subtopics" => [{ "name" => "Nicht zugeordnet", "resource_ids" => [left_out.id] }] }]
  end
  let(:report) { described_class.new(phase, "topic") }
  let(:one_topic) { "1 #{I18n.t("custom.ai_stats.topic_clustering.category_groups")}" }

  before do
    evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, data: { "ai_stats" => { "topic_clustering" => topics } }
    )
  end

  it "counts one topic and both contributions" do
    expect(report.topics_count).to eq(1)
    expect(report.resources_count).to eq(2)
  end

  it "lists them in the PDF" do
    pdf = PdfServices::ClusteringExporter.new(report).call
    text = PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join(" ").gsub(/\s+/, " ")

    expect(text).to include(one_topic, "Nicht zugeordnet", "Zebrastreifen")
  end

  it "lists them in the CSV" do
    rows = CSV.parse(CsvServices::ClusteringExporter.new(report).call, col_sep: ";", headers: true)

    expect(rows.map { it.fields[0..3] }).to include(
      ["Nicht zugeordnet", "Nicht zugeordnet", left_out.id.to_s, "Zebrastreifen"]
    )
  end

  it "counts one topic in the ODT and DOCX summary" do
    odt = OdtServices::ClusteringExporter.new(report).send(:summary)
    docx = DocxServices::ClusteringExporter.new(report).send(:summary)

    expect([odt.delete("*"), docx]).to all(include(one_topic))
  end
end
