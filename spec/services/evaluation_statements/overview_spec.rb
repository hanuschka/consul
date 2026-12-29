require "rails_helper"

describe EvaluationStatements::Overview do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:overview) { EvaluationStatements::Overview.new(phase) }

  def proposal(description)
    create(:proposal, projekt_phase: phase, admin_accepted: true, description: description)
  end

  def read!(contribution, *statements, status: :done)
    source = phase.evaluation_sources.create!(
      source: contribution, status: status,
      text_digest: EvaluationStatements::ContributionText.new(contribution).digest
    )
    statements.each { source.evaluation_statements.create!(kind: :problem, label: "Kurz", **it) }
    source
  end

  it "tells read, failed, edited and unread contributions apart" do
    read, failed, edited, unread = Array.new(4) { proposal("Text #{it}") }
    read!(read, { start_pos: 0, end_pos: 4 })
    read!(failed, { start_pos: 0, end_pos: 4 }, status: :failed)
    read!(edited, { start_pos: 0, end_pos: 4 })
    edited.update!(description: "Neuer Text")

    entries = overview.entries(overview.ids)

    expect(entries.map(&:contribution)).to eq([unread, edited, failed, read])
    expect(entries.map(&:state)).to eq(%i[unread edited failed read])
    expect(entries.map { it.statements.size }).to eq([0, 0, 1, 1])
    expect(overview.total).to eq(4)
    expect(overview.count(:unread, :edited)).to eq(2)
    expect(overview.statements_count).to eq(2)
  end

  it "leaves out hidden contributions and dismissed statements" do
    read!(proposal("Verborgen"), { start_pos: 0, end_pos: 4 }).source.hide
    read!(proposal("Sichtbar"), { start_pos: 0, end_pos: 4 },
{ start_pos: 0, end_pos: 4, dismissed_at: Time.current })

    expect(overview.total).to eq(1)
    expect(overview.statements_count).to eq(1)
    expect(overview.entries(overview.ids).sole.statements.size).to eq(1)
  end

  it "orders the statements by their place in the text" do
    read!(proposal("Eins. Zwei. Drei."), { start_pos: 6, end_pos: 11 }, { start_pos: 0, end_pos: 5 })

    expect(overview.entries(overview.ids).sole.statements.map(&:start_pos)).to eq([0, 6])
  end
end
