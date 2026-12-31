require "rails_helper"

describe PdfServices::EvaluationPdfSelection, :evaluation_statements do
  let(:selection) { PdfServices::EvaluationPdfSelection }
  let(:phase) { create(:proposal_phase) }
  let(:evaluation) { phase.projekt.create_projekt_evaluation!(status: :completed) }
  let(:theme) { phase.evaluation_themes.create!(title: "Schatten") }

  before do
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, data: { "phase_id" => phase.id, "phase_type" => phase.type }
    )
    read_proposal(phase, "Baum", theme: theme)
  end

  def offered
    selection.pdf_available_sections(phase.type, phase: phase)
  end

  it "offers the themes in the PDF once one is approved" do
    expect(offered).not_to include("themes")

    theme.approve!(create(:user))

    expect(offered).to include("themes")
    expect(selection.all(evaluation)).to be_include_section(phase.id, "themes")
    expect(selection.defaults_for(evaluation: evaluation, phase_id: phase.id, section_group: "ai"))
      .to be_include_section(phase.id, "themes")
  end

  it "does not offer them without a statement that counts, or while the setting is off" do
    theme.approve!(create(:user))
    proposal = statement("Baum").evaluation_source.source
    proposal.hide
    expect(offered).not_to include("themes")

    proposal.restore
    expect(offered).to include("themes")

    Setting["ai.evaluation_statements"] = ""
    expect(offered).not_to include("themes")
  end

  it "has a switch of its own wherever the feature is on, but is not one of the available sections" do
    expect(selection.visibility_sections(phase.type, phase: phase)).to include("themes")
    expect(selection.available_sections(phase.type, phase: phase)).not_to include("themes")
    expect(selection.visibility_sections("ProjektPhase::VotingPhase", phase: create(:voting_phase)))
      .not_to include("themes")

    Setting["ai.evaluation_statements"] = ""
    expect(selection.visibility_sections(phase.type, phase: phase)).not_to include("themes")
  end

  it "follows the switch in the preselection of the PDF" do
    theme.approve!(create(:user))
    visibility = phase.create_projekt_phase_evaluation_visibility!
    chosen = -> { selection.defaults_for(evaluation: evaluation, phase_id: phase.id) }
    expect(chosen.call).not_to be_include_section(phase.id, "themes")

    visibility.update!(show_themes: true)
    expect(chosen.call).to be_include_section(phase.id, "themes")
  end

  it "offers one version of the themes: the automatic ones only until a theme is approved" do
    expect(offered).to include("topic_clustering")

    theme.approve!(create(:user))
    expect(offered).to include("themes")
    expect(offered).not_to include("topic_clustering")
    expect(selection.all(evaluation)).not_to be_include_section(phase.id, "topic_clustering")

    theme.withdraw_approval!
    expect(offered).to include("topic_clustering")
    expect(offered).not_to include("themes")
  end

  it "keeps the section preselected when visitors see the other version" do
    theme.approve!(create(:user))
    phase.create_projekt_phase_evaluation_visibility!(show_topic_clustering: true)

    expect(selection.defaults_for(evaluation: evaluation, phase_id: phase.id))
      .to be_include_section(phase.id, "themes")
  end

  it "takes the version that counts now from a form that was opened before" do
    params = ->(section) { { phase_ids: [phase.id], sections: { phase.id.to_s => [section, "tone"] }} }
    chosen = selection.from_params(evaluation, params.call("themes"))
    expect(chosen.sections_by_phase[phase.id]).to contain_exactly("topic_clustering", "tone")

    theme.approve!(create(:user))
    chosen = selection.from_params(evaluation, params.call("topic_clustering"))
    expect(chosen.sections_by_phase[phase.id]).to contain_exactly("themes", "tone")
  end

  it "accepts them from the form" do
    theme.approve!(create(:user))
    chosen = selection.from_params(evaluation, phase_ids: [phase.id],
                                               sections: { phase.id.to_s => ["themes"] })

    expect(chosen).to be_include_section(phase.id, "themes")
  end
end
