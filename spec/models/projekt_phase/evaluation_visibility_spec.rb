require "rails_helper"

describe ProjektPhase do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:evaluation) { phase.projekt.create_projekt_evaluation!(status: :completed) }

  def complete_row(data)
    evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :completed, data: data)
    phase.reload
  end

  describe "#publicly_visible_evaluation_tabs" do
    it "shows no tab before an admin has chosen any section" do
      complete_row("full_stats" => { "timeline" => { "total_submissions" => 3 } })

      expect(phase.publicly_visible_evaluation_tabs).to eq []
    end

    it "shows the stats tab for a released section with data and the ai tab for a released AI section" do
      phase.create_projekt_phase_evaluation_visibility!(show_timeline: true, show_key_findings: true,
                                                        show_budget_segments: false)
      complete_row("full_stats" => { "timeline" => { "total_submissions" => 3 } }, "key_findings" => ["Shade"])

      expect(phase.publicly_visible_evaluation_tabs).to eq %w[stats ai]
    end

    it "hides a released section without data" do
      phase.create_projekt_phase_evaluation_visibility!(show_timeline: true, show_budget_segments: false)
      complete_row("full_stats" => { "timeline" => { "total_submissions" => 0 } })

      expect(phase.publicly_visible_evaluation_tabs).to eq []
    end

    it "never shows the key figures and the heatmap in the footer" do
      phase.create_projekt_phase_evaluation_visibility!(show_kpis: true, show_heatmap: true,
                                                        show_budget_segments: false)
      complete_row("full_stats" => { "heatmap" => { "coordinates" => [[50.0, 8.0, 1.0]] } })

      expect(phase.publicly_visible_evaluation_tabs).to eq []
    end

    it "shows the poll stats tab when the poll stats are released" do
      phase.create_projekt_phase_evaluation_visibility!(show_poll_stats: true, show_budget_segments: false)
      complete_row({})

      expect(phase.publicly_visible_evaluation_tabs).to eq ["poll_stats"]
    end
  end

  describe "#evaluation_tab_publicly_visible?" do
    it "follows the released sections once the phase evaluation is completed" do
      phase.create_projekt_phase_evaluation_visibility!(show_key_findings: true, show_budget_segments: false)
      complete_row("key_findings" => ["Shade"])

      expect(phase.evaluation_tab_publicly_visible?("ai")).to be true
      expect(phase.evaluation_tab_publicly_visible?("stats")).to be false
    end

    it "follows the phase settings before the phase evaluation is completed" do
      phase.settings.find_by!(key: "feature.general.public_ai_stats").update!(value: "active")
      phase.reload

      expect(phase.evaluation_tab_publicly_visible?("ai")).to be true
      expect(phase.evaluation_tab_publicly_visible?("stats")).to be false
      expect(phase.evaluation_tab_publicly_visible?("poll_stats")).to be false
    end
  end
end
