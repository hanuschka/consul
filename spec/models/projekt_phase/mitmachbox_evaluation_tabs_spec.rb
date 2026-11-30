require "rails_helper"

# The public side stays without Mitmachbox AI: the public evaluation tabs and
# the WhatsApp results (both read #publicly_visible_evaluation_tabs) never list
# "ai" for a Mitmachbox phase, even when an admin switches the findings on.
describe ProjektPhase, "#publicly_visible_evaluation_tabs" do
  let(:projekt) { create(:projekt) }
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed) }
  let(:finding) do
    { "label" => "Zustimmung", "title" => "Hohe Zustimmung", "body" => "30 von 40", "sentiment" => "positive",
      "references" => [] }
  end

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(true) }

  def evaluate(phase, data)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, data: data.merge("phase_type" => phase.type)
    )
  end

  it "does not list ai for a Mitmachbox phase even with show_key_findings on" do
    phase = create(:mitmachbox_phase, projekt: projekt, active: true)
    evaluate(phase, "stats" => { "linked" => true, "published" => true, "responses_total" => 5,
                                 "results" => { "channels" => [{ "source" => "device", "count" => 5 }] } },
                    "key_findings" => [finding])
    ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_channels: true, show_key_findings: true,
                                             show_ai_questions: true)

    expect(phase.reload.publicly_visible_evaluation_tabs).to eq(["stats"])
  end

  it "does not list ai for the themes of the free texts, with the switch and the visibility on" do
    phase = create(:mitmachbox_phase, projekt: projekt, active: true)
    phase.settings.find_by(key: "feature.mitmachbox.ai_open_answers").update!(value: "active")
    themes = { "tone" => "Sachlich, kritisch",
              "questions" => [{ "question_id" => 1, "themes" => [{ "title" => "Bänke", "summary" => "", "count" => 4 }] }] }
    evaluate(phase, "open_answer_themes" => themes)
    ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_open_answer_themes: true)
    phase = ProjektPhase.find(phase.id)

    expect(phase.publicly_visible_evaluation_tabs).to eq([])
    expect(Whatsapp::PublishedResultsQuery.public_section_for(phase)).to be_nil
  end

  it "still lists ai for a comment phase" do
    phase = ProjektPhase.find(create(:projekt_phase, projekt: projekt, type: "ProjektPhase::CommentPhase").id)
    evaluate(phase, "key_findings" => [finding])
    ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_key_findings: true)

    expect(phase.reload.publicly_visible_evaluation_tabs).to eq(["ai"])
  end
end
