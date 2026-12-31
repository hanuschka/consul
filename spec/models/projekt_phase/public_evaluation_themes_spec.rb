require "rails_helper"

describe ProjektPhase, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:theme) { phase.evaluation_themes.create!(title: "Schatten", approved_at: 1.minute.from_now) }

  before do
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    phase.create_projekt_phase_evaluation_visibility!(show_themes: true, show_budget_segments: false)
    read_proposal(phase, "Baum", theme: theme)
  end

  def complete_evaluation(data = {})
    evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
    evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :completed, data: data)
    phase.reload
  end

  it "opens the AI tab for the themes alone, with and without an evaluation" do
    expect(phase).to be_public_evaluation_themes
    expect(phase.evaluation_tab_publicly_visible?("ai")).to be(true)
    expect(phase.evaluation_tab_publicly_visible?("stats")).to be(false)

    complete_evaluation

    expect(phase.publicly_visible_evaluation_tabs).to eq(["ai"])
    expect(phase.publicly_visible_analysis_tabs).to eq([])
  end

  it "keeps the tab shut without the switch" do
    phase.projekt_phase_evaluation_visibility.update!(show_themes: false)

    expect(phase).not_to be_public_evaluation_themes
    expect(phase.evaluation_tab_publicly_visible?("ai")).to be(false)
    expect(complete_evaluation.publicly_visible_evaluation_tabs).to eq([])
  end

  it "keeps the tab shut while the feature is off or no theme is approved" do
    Setting["ai.evaluation_statements"] = ""
    expect(phase.evaluation_tab_publicly_visible?("ai")).to be(false)

    Setting["ai.evaluation_statements"] = "active"
    theme.withdraw_approval!
    expect(phase.evaluation_tab_publicly_visible?("ai")).to be(false)
  end

  it "looks for themes once per phase that was loaded, but follows the switch" do
    allow(EvaluationStatements::PublicThemes).to receive(:new).and_call_original

    3.times { expect(phase).to be_public_evaluation_themes }
    expect(EvaluationStatements::PublicThemes).to have_received(:new).once

    phase.projekt_phase_evaluation_visibility.update!(show_themes: false)
    expect(phase).not_to be_public_evaluation_themes

    phase.projekt_phase_evaluation_visibility.update!(show_themes: true)
    theme.withdraw_approval!
    expect(phase.reload).not_to be_public_evaluation_themes
  end

  it "tells the analysis apart from the themes" do
    expect(phase.analysis_tab_publicly_visible?("ai")).to be(false)

    phase.settings.find_or_create_by!(key: "feature.general.public_ai_stats").update!(value: "active")
    expect(ProjektPhase.find(phase.id).analysis_tab_publicly_visible?("ai")).to be(true)
  end

  it "names the tab once when there is an analysis as well" do
    phase.projekt_phase_evaluation_visibility.update!(show_key_findings: true)
    complete_evaluation("key_findings" => ["Schatten"])

    expect(phase.publicly_visible_evaluation_tabs).to eq(["ai"])
    expect(phase.publicly_visible_analysis_tabs).to eq(["ai"])
  end

  it "lets the WhatsApp bot link to the evaluation only while there is something to see" do
    complete_evaluation
    expect(Whatsapp::PublishedResultsQuery.public_section_for(phase)).to eq("ai_evaluation")

    theme.withdraw_approval!
    expect(Whatsapp::PublishedResultsQuery.public_section_for(phase.reload)).to be_nil
  end

  describe "#shown_themes_section" do
    let(:visibility) { phase.projekt_phase_evaluation_visibility }

    def section
      phase.reload.shown_themes_section
    end

    it "is the version that was chosen for visitors" do
      expect(section).to eq "themes"

      visibility.update!(themes_choice: "automatic")
      expect(section).to eq "topic_clustering"
    end

    it "is the version that counts while visitors see none" do
      visibility.update!(themes_choice: "none")
      expect(section).to eq "themes"

      theme.withdraw_approval!
      expect(section).to eq "topic_clustering"
    end

    it "is the automatic one without anything approved or without the function" do
      theme.withdraw_approval!
      expect(section).to eq "topic_clustering"

      theme.update!(approved_at: 1.minute.from_now)
      Setting["ai.evaluation_statements"] = ""
      expect(section).to eq "topic_clustering"
    end
  end
end
