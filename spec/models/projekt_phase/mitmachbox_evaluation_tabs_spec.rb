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

  it "still lists ai for a comment phase" do
    phase = ProjektPhase.find(create(:projekt_phase, projekt: projekt, type: "ProjektPhase::CommentPhase").id)
    evaluate(phase, "key_findings" => [finding])
    ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_key_findings: true)

    expect(phase.reload.publicly_visible_evaluation_tabs).to eq(["ai"])
  end
end
