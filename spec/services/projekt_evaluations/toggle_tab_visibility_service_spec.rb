require "rails_helper"

describe ProjektEvaluations::ToggleTabVisibilityService do
  let(:phase) { create(:proposal_phase, active: true) }

  def visibility
    phase.reload.projekt_phase_evaluation_visibility
  end

  context "with a completed phase evaluation" do
    before do
      evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
      evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :completed)
    end

    it "switches on every available AI section for the ai tab" do
      described_class.call(projekt_phase: phase, tab: "ai", visible: "1")

      expect(visibility.visible_sections).to match_array(
        %w[phase_summary tone ai_summary label_sentiment key_findings topic_clustering semantic_clustering
           ai_questions budget_segments]
      )
    end

    it "switches on every available non-AI section for the stats tab" do
      described_class.call(projekt_phase: phase, tab: "stats", visible: "1")

      expect(visibility.visible_sections).to match_array(
        %w[kpis key_metrics ranking timeline user_segments heatmap budget_segments]
      )
    end

    it "leaves the switch of the themes off when the AI tab is switched on, and takes them along when off" do
      described_class.call(projekt_phase: phase, tab: "ai", visible: "1")
      expect(visibility.show_themes).to be(false)

      visibility.update!(show_themes: true)
      described_class.call(projekt_phase: phase, tab: "stats", visible: "0")
      described_class.call(projekt_phase: phase, tab: "ai", visible: "1")
      expect(visibility.show_themes).to be(true)

      described_class.call(projekt_phase: phase, tab: "ai", visible: "0")
      expect(visibility.show_themes).to be(false)
    end

    it "keeps the approved themes public when the AI tab is switched on" do
      phase.create_projekt_phase_evaluation_visibility!(show_themes: true)

      ProjektEvaluations::ToggleTabVisibilityService.call(projekt_phase: phase, tab: "ai", visible: "1")

      expect(visibility.themes_choice).to eq "approved"
      expect(visibility.show_key_findings).to be true
    end

    it "does not publish the automatic themes while there are approved ones", :evaluation_statements do
      allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
      Setting["ai.evaluation_statements"] = "active"
      theme = phase.evaluation_themes.create!(title: "Schatten", approved_at: 1.minute.from_now)
      read_proposal(phase, "Baum", theme: theme)

      ProjektEvaluations::ToggleTabVisibilityService.call(projekt_phase: phase, tab: "ai", visible: "1")
      expect(visibility.themes_choice).to eq "none"

      visibility.update!(themes_choice: "automatic")
      ProjektEvaluations::ToggleTabVisibilityService.call(projekt_phase: phase, tab: "ai", visible: "1")
      expect(visibility.themes_choice).to eq "automatic"
    end

    it "switches only the poll stats for the poll_stats tab" do
      described_class.call(projekt_phase: phase, tab: "poll_stats", visible: "1")

      expect(visibility.show_poll_stats).to be true
      expect(visibility.visible_sections).to eq ["budget_segments"]
    end
  end

  context "without a completed phase evaluation" do
    it "switches the phase setting for the tab" do
      described_class.call(projekt_phase: phase, tab: "ai", visible: "1")
      described_class.call(projekt_phase: phase, tab: "stats", visible: "1")

      phase.reload
      expect(phase.feature?("general.public_ai_stats")).to be true
      expect(phase.feature?("general.public_kpi_stats")).to be true
      expect(visibility).to be_nil
    end

    it "switches the phase setting off again" do
      described_class.call(projekt_phase: phase, tab: "ai", visible: "1")
      described_class.call(projekt_phase: phase.reload, tab: "ai", visible: "0")

      expect(phase.reload.feature?("general.public_ai_stats")).to be false
    end
  end

  it "switches the themes off with the AI tab before there is an evaluation" do
    phase.create_projekt_phase_evaluation_visibility!(show_themes: true)

    described_class.call(projekt_phase: phase, tab: "ai", visible: "0")

    expect(visibility.show_themes).to be(false)
  end

  it "ignores an unknown tab" do
    expect(described_class.call(projekt_phase: phase, tab: "report", visible: "1")).to be false
  end
end
