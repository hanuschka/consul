require "rails_helper"

describe EvaluationStatements::AssignThemes, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:themes) { %w[Schatten Wege].map { phase.evaluation_themes.create!(title: it) } }
  let(:statements) { EvaluationStatement.order(:id) }

  before do
    read_proposal(phase, "Schatten fehlt", "Weg kaputt", "Danke", "Übersehen")
    allow(Rails.logger).to receive(:warn)
  end

  def assign(*pairs)
    assignments = pairs.map { |number, theme| { number: number, theme: theme } }
    prompts = stub_evaluation_model { { assignments: assignments } }
    [EvaluationStatements::AssignThemes.call(phase, themes, statements), prompts]
  end

  it "stores the themes, tells none from not answered and ignores invented numbers" do
    result, prompts = assign([1, 1], [2, 2], [3, 0], [4, 7], [9, 1], [1, 2])

    expect(result).to be(true)
    expect(statements.reload.map { it.evaluation_theme&.title }).to eq(["Schatten", "Wege", nil, nil])
    expect(statements.ungrouped.map(&:label)).to eq(["Übersehen"])
    expect(prompts.sole).to include('"text":"Weg kaputt"}', '{"nummer":1,"titel":"Schatten"}')
    expect(AiUsageRecord::FEATURES).to include(described_class::FEATURE)
  end

  it "tells which contribution a statement comes from" do
    statement("Weg kaputt").evaluation_source.source.update!(title: "Spielplatz am See")
    comment = create(:comment, body: "<p>Die Bänke am Ufer sind morsch.</p>#{"Bitte bald. " * 30}")
    phase.evaluation_sources.create!(source: comment, status: :done)
         .evaluation_statements.create!(start_pos: 0, end_pos: 9, kind: :problem, label: "Morsch")

    _result, prompts = assign([1, 1])
    sent = JSON.parse(prompts.sole[/Aussagen \(JSON\): (.*)/, 1])

    expect(sent.map { it["beitrag"].length }.max).to be <= described_class::CONTEXT_MAX
    expect(sent.second).to include("text" => "Weg kaputt", "beitrag" => "Spielplatz am See")
    expect(sent.last).to include("text" => "Morsch", "beitrag" => start_with("Die Bänke am Ufer"))
  end

  it "fails when nothing could be placed" do
    expect(assign([9, 1]).first).to be(false)
    expect(assign.first).to be(false)
    expect(statements.ungrouped.count).to eq(4)
  end

  it "never moves a statement that has been placed or dismissed" do
    statement("Schatten fehlt").update!(evaluation_theme: themes.last, assigned_at: 1.day.ago)
    statement("Weg kaputt").update!(dismissed_at: Time.current)

    assign([1, 1], [2, 2])

    expect(statement("Schatten fehlt").evaluation_theme).to eq(themes.last)
    expect(statement("Weg kaputt").evaluation_theme).to be_nil
  end
end
