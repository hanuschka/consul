require "rails_helper"

describe ProjektEvaluations::UpdateVisibilityService do
  let(:projekt) { create(:projekt) }
  let!(:proposal_phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let!(:comment_phase) { create(:comment_phase, projekt: projekt, active: true) }

  it "writes the sections of every phase and switches off whatever is not sent" do
    comment_phase.create_projekt_phase_evaluation_visibility!(show_timeline: true, show_poll_stats: true)

    described_class.call(
      projekt: projekt,
      phase_params: { proposal_phase.id.to_s => { "show_kpis" => "1", "show_ranking" => "true" } }
    )

    expect(proposal_phase.reload.projekt_phase_evaluation_visibility.visible_sections)
      .to contain_exactly("kpis", "ranking")
    comment_visibility = comment_phase.reload.projekt_phase_evaluation_visibility
    expect(comment_visibility.visible_sections).to eq []
    expect(comment_visibility.show_poll_stats).to be true
  end

  it "takes the version of the themes as one choice" do
    choose = lambda do |choice|
      phase_params = { proposal_phase.id.to_s => { "themes_choice" => choice }}
      ProjektEvaluations::UpdateVisibilityService.call(projekt: projekt, phase_params: phase_params)
      proposal_phase.reload.projekt_phase_evaluation_visibility.themes_choice
    end

    expect(choose.call("automatic")).to eq "automatic"
    expect(choose.call("approved")).to eq "approved"
    expect(choose.call("none")).to eq "none"
    expect(choose.call("anything")).to eq "none"
  end
end
