require "rails_helper"

# The themes of a phase exist in two versions, visitors see one of them at most.
describe ProjektPhaseEvaluationVisibility do
  let(:visibility) { create(:proposal_phase).create_projekt_phase_evaluation_visibility! }

  it "names the version that is shown" do
    expect(visibility.themes_choice).to eq "none"

    visibility.update!(show_topic_clustering: true)
    expect(visibility.themes_choice).to eq "automatic"

    visibility.update!(show_topic_clustering: false, show_themes: true)
    expect(visibility.themes_choice).to eq "approved"
  end

  it "sets both switches with one choice" do
    { "approved" => [true, false], "automatic" => [false, true], "none" => [false, false] }
      .each do |choice, switches|
        visibility.update!(themes_choice: choice)
        expect([visibility.show_themes, visibility.show_topic_clustering]).to eq switches
      end
  end

  it "never keeps both on: the one switched on last wins" do
    visibility.update!(show_topic_clustering: true)
    visibility.update!(show_themes: true)
    expect(visibility.reload.themes_choice).to eq "approved"
    expect(visibility.show_topic_clustering).to be false

    visibility.update!(show_topic_clustering: true)
    expect(visibility.reload.themes_choice).to eq "automatic"
    expect(visibility.show_themes).to be false
  end

  it "prefers the approved themes when both are switched on at once" do
    visibility.update!(show_topic_clustering: true, show_themes: true)

    expect(visibility.reload.themes_choice).to eq "approved"
  end
end
