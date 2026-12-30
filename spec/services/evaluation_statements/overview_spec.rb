require "rails_helper"

describe EvaluationStatements::Overview, :evaluation_statements do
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
    expect(overview.figures.total).to eq(2)
  end

  it "leaves out hidden contributions and dismissed statements" do
    read!(proposal("Verborgen"), { start_pos: 0, end_pos: 4 }).source.hide
    read!(proposal("Sichtbar"), { start_pos: 0, end_pos: 4 },
          { start_pos: 0, end_pos: 4, dismissed_at: Time.current })

    expect(overview.total).to eq(1)
    expect(overview.figures).to have_attributes(total: 2, dismissed: 1)
    expect(overview.entries(overview.ids).sole.statements.size).to eq(1)
  end

  it "orders the statements by their place in the text" do
    read!(proposal("Eins. Zwei. Drei."), { start_pos: 6, end_pos: 11 }, { start_pos: 0, end_pos: 5 })

    expect(overview.entries(overview.ids).sole.statements.map(&:start_pos)).to eq([0, 6])
  end

  describe "themes and figures" do
    let(:theme) { phase.evaluation_themes.create!(title: "Schatten") }

    it "adds up, whatever happened to a statement" do
      read_proposal(phase, "Zugeordnet", "Verworfen", theme: theme)
      read_proposal(phase, "Neu", "Ohne Thema")
      statement("Verworfen").update!(dismissed_at: Time.current)
      statement("Ohne Thema").update!(assigned_at: Time.current)

      expect(overview.figures.to_h)
        .to eq(total: 4, assigned: 1, unassigned: 2, dismissed: 1, ungrouped: 1)
    end

    it "counts nothing that is hidden, withdrawn or edited" do
      hidden, retired, edited = Array.new(3) { read_proposal(phase, "Schatten fehlt", theme: theme) }
      hidden.hide
      retired.update_columns(retired_at: Time.current)
      edited.update!(description: "Etwas anderes")

      expect(overview.figures.total).to eq(0)
      expect(overview.themes.sole).to have_attributes(statements_count: 0, people_count: 0)
    end

    it "counts persons, also those staff has entered something for" do
      author = create(:user)
      read_proposal(phase, "Eins", "Zwei", theme: theme, author: author)
      read_proposal(phase, "Drei", theme: theme, author: author)
      ["Erika", "erika ", "Max"].each do |name|
        read_proposal(phase, "Vier", theme: theme, author: author, on_behalf_of: name)
      end

      expect(overview.themes.sole).to have_attributes(statements_count: 6, people_count: 3)
    end

    it "puts the largest theme first and counts what is new since the approval" do
      small = phase.evaluation_themes.create!(title: "Wege", approved_at: 1.hour.ago)
      read_proposal(phase, "Eins", "Zwei", theme: theme)
      read_proposal(phase, "Drei", theme: small)

      expect(overview.themes.map { [it.theme, it.new_count] }).to eq([[theme, 0], [small, 1]])
      small.approve!(create(:user))
      expect(EvaluationStatements::Overview.new(phase).themes.last.new_count).to eq(0)
    end

    it "treats the theme of another phase as none" do
      foreign = create(:proposal_phase).evaluation_themes.create!(title: "Fremd")
      read_proposal(phase, "Umgezogen", theme: foreign)

      expect(overview.figures).to have_attributes(assigned: 0, unassigned: 1)
      expect(overview.unassigned.map(&:label)).to eq(["Umgezogen"])
    end

    it "knows what a restart would lose" do
      read_proposal(phase, "Verschoben", "Verworfen", "Unberührt", theme: theme)
      statement("Verschoben").update!(edited_at: Time.current)
      statement("Verworfen").update!(dismissed_at: Time.current)
      theme.update!(edited_at: Time.current, approved_at: Time.current, response: "Wir pflanzen.")
      phase.evaluation_themes.create!(title: "Eigenes", origin: :manual)

      expect(overview.losses).to eq(corrections: 4, approvals: 1, responses: 1)
    end

    it "cuts the passages out of the contributions" do
      proposal = read_proposal(phase, "Schatten fehlt", description: "Zu heiß. Mehr Bäume.", title: "Park")
      statement("Schatten fehlt").update!(start_pos: 9, end_pos: 20)

      expect(overview.passages([statement("Schatten fehlt")]).sole)
        .to have_attributes(contribution: proposal, title: "Park", quote: "Mehr Bäume.")
    end
  end
end
