require "rails_helper"

describe ProjektEvaluations::ToggleSectionVisibilityService do
  let(:phase) { create(:proposal_phase, active: true) }

  it "creates the visibility record and switches the section on" do
    described_class.call(projekt_phase: phase, section_key: "timeline", visible: "true")

    visibility = phase.reload.projekt_phase_evaluation_visibility
    expect(visibility.show_timeline).to be true
    expect(visibility.visible_sections).to eq ["timeline", "budget_segments"]
  end

  it "switches a section off again" do
    described_class.call(projekt_phase: phase, section_key: "timeline", visible: "true")
    described_class.call(projekt_phase: phase.reload, section_key: "timeline", visible: "false")

    expect(phase.reload.projekt_phase_evaluation_visibility.show_timeline).to be false
  end

  it "ignores an unknown section" do
    expect(described_class.call(projekt_phase: phase, section_key: "poll_stats", visible: "true")).to be false
    expect(phase.reload.projekt_phase_evaluation_visibility).to be_nil
  end
end
