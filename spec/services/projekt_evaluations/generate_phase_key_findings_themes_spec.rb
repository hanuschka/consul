require "rails_helper"

describe ProjektEvaluations::GeneratePhaseKeyFindings, :evaluation_statements do
  let(:phase) { create(:comment_phase) }
  let!(:comment) { create(:comment, commentable: phase, body: "Es ist zu laut hier. Bitte Tempo 30.") }
  let(:theme) { phase.evaluation_themes.create!(title: "Lärm", summary: "Der Verkehr stört.") }
  let(:data) do
    { phase_type: phase.type, phase_title: "Kommentare", phase_id: phase.id,
      stats: { comments_count: 1, unique_commenters: 1,
               top_comments: [{ id: comment.id, body: comment.body }] }}
  end

  let(:generator) { described_class.new(data, projekt_phase: phase) }

  before do
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    source = phase.evaluation_sources.create!(
      source: comment, status: :done, text_digest: EvaluationStatements::ContributionText.new(comment).digest
    )
    source.evaluation_statements.create!(start_pos: 0, end_pos: 20, kind: :problem, label: "Lärm",
                                         evaluation_theme: theme)
  end

  def prompt
    prompts = []
    chat = instance_double(RubyLLM::Chat)
    allow(chat).to receive_messages(with_schema: chat, with_instructions: chat)
    allow(chat).to receive(:ask) do |text|
      prompts << text
      RubyLLM::Message.new(role: :assistant, content: { findings: [] }.to_json)
    end
    allow(Ai::RubyLlmFactory).to receive(:chat).and_return(chat)
    generator.call
    prompts.sole
  end

  it "sends the approved themes with their figures instead of the first comments" do
    theme.approve!(create(:user))

    expect(prompt).to include("Comments: 1").and include('"Lärm" (1 statements by 1 people)')
      .and include("Der Verkehr stört.").and include("comment id=#{comment.id}: \"Es ist zu laut hier.\"")
    expect(prompt).not_to include("Tempo 30")
  end

  it "remembers which themes it has used" do
    theme.approve!(create(:user))
    phase.evaluation_themes.create!(title: "Entwurf")

    expect { prompt }.to change(generator, :themes).from([]).to([{ id: theme.id, title: "Lärm" }])
  end

  it "works as before while no theme is approved" do
    expect(prompt).to eq(<<~TEXT)
      Phase: "Kommentare" (type: CommentPhase)

      Data (each source item includes an id you must cite exactly):
      Comments: 1
      Unique commenters: 1

      Comments:
        - comment id=#{comment.id}: "Es ist zu laut hier. Bitte Tempo 30."

    TEXT
  end

  it "adds the themes to the most supported proposals" do
    proposal_phase = create(:proposal_phase)
    proposal = read_proposal(proposal_phase, "Baum", theme: proposal_phase.evaluation_themes.create!(
      title: "Schatten", approved_at: Time.current
    ))
    read_proposal(proposal_phase, "Bank", theme: proposal_phase.evaluation_themes.create!(title: "Entwurf"))
    data.merge!(phase_type: proposal_phase.type,
                stats: { proposals_count: 2,
                         top_proposals: [{ id: proposal.id, title: "Oben", rank: 1, supports: 3 }] })
    allow(self).to receive(:phase).and_return(proposal_phase)

    expect(prompt).to include("rank=1: \"Oben\"").and include("\"Schatten\" (1 statements by 1 people)")
      .and include("    - proposal id=#{proposal.id}: \"Mehr Schatten am See\"")
    expect(prompt).not_to include("Entwurf")
  end
end
