require "rails_helper"

describe PdfServices::ClusteringExporter do
  let(:phase) { create(:proposal_phase, projekt: create(:projekt, name: "Spielplatz → Детская площадка")) }
  let(:clustering_data) do
    [{ "name" => "Grün „Bäume“ ß 😀", "subtopics" => [{ "name" => "Тень → Schatten", "resource_ids" => [] }] }]
  end
  let(:report) { ProjektPhase::ClusteringReport.new(phase, "topic") }

  before do
    evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase,
      status: :completed,
      data: { "ai_stats" => { "topic_clustering" => clustering_data } }
    )
  end

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  it "prints arrows, Cyrillic and German typography and leaves out emoji" do
    text = pdf_text(described_class.new(report).call)

    expect(text).to include "Grün „Bäume“ ß"
    expect(text).to include "Тень → Schatten"
    expect(text).not_to include "😀"
  end
end
