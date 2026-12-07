require "rails_helper"

describe PdfServices::ClusteringExporter do
  let(:phase) { create(:proposal_phase, projekt: create(:projekt, name: "Spielplatz → Детская площадка")) }
  let(:clustering_data) do
    [{ "name" => "Grün „Bäume“ ß 😀", "subtopics" => [{ "name" => "Тень → Schatten", "resource_ids" => [] }] }]
  end

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  it "prints arrows, Cyrillic and German typography and leaves out emoji" do
    pdf = described_class.new(projekt_phase: phase, clustering_data: clustering_data, clustering_type: :topic).call
    text = pdf_text(pdf)

    expect(text).to include "Grün „Bäume“ ß"
    expect(text).to include "Тень → Schatten"
    expect(text).not_to include "😀"
  end
end
