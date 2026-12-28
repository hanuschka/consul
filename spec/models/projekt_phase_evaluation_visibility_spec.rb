require "rails_helper"

describe ProjektPhaseEvaluationVisibility do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }

  describe "Mitmachbox switches" do
    %w[channels hours languages crosstabs rounds open_answer_themes].each do |key|
      it "knows #{key} and defaults it to hidden" do
        visibility = described_class.create!(projekt_phase: phase)

        expect(described_class::SECTION_KEYS).to include(key)
        expect(described_class::SECTION_COLUMNS).to include("show_#{key}")
        expect(visibility["show_#{key}"]).to be(false)
        expect(visibility.visible_sections).not_to include(key)
      end

      it "shows #{key} once its switch is on" do
        visibility = described_class.create!(projekt_phase: phase, "show_#{key}" => true)

        expect(visibility.include_section?(key)).to be(true)
        expect(visibility.visible_sections).to include(key)
        expect(visibility).to be_any_visible
      end
    end
  end

  describe "ProjektPhase#publicly_visible_evaluation_tabs for a Mitmachbox phase" do
    let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed) }
    let(:stats) do
      {
        "linked" => true, "published" => true, "responses_total" => 5,
        "results" => { "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 5 }] }
      }
    end

    before do
      evaluation.projekt_phase_evaluations.create!(
        projekt_phase: phase, status: :completed,
        data: { "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => stats }
      )
    end

    it "offers the stats tab when a switched-on section has data" do
      described_class.create!(projekt_phase: phase, show_channels: true)

      expect(phase.reload.publicly_visible_evaluation_tabs).to eq(["stats"])
    end

    it "offers no tab when the switched-on section has no data" do
      described_class.create!(projekt_phase: phase, show_crosstabs: true)

      expect(phase.reload.publicly_visible_evaluation_tabs).to eq([])
    end

    it "offers no tab for the KPIs alone, as everywhere in the footer" do
      described_class.create!(projekt_phase: phase, show_kpis: true)

      expect(phase.reload.publicly_visible_evaluation_tabs).to eq([])
    end
  end
end
