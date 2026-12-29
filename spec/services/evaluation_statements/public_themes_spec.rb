require "rails_helper"

describe EvaluationStatements::PublicThemes, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:theme) { new_theme("Schatten", summary: "Es ist zu heiß.") }
  let(:public_themes) { EvaluationStatements::PublicThemes.new(phase) }

  def new_theme(title, **attributes)
    phase.evaluation_themes.create!(title: title, approved_at: 1.minute.from_now, **attributes)
  end

  def quotes
    public_themes.themes.flat_map(&:passages).map(&:quote)
  end

  it "counts what it shows, the largest theme first" do
    author = create(:user)
    read_proposal(phase, "Baum", "Segel", theme: theme, author: author)
    read_proposal(phase, "Dach", theme: theme, author: author)
    read_proposal(phase, "Bank", theme: new_theme("Sitzen"))
    big = new_theme("Hitze")
    4.times { read_proposal(phase, "Hitze #{it}", theme: big) }
    read_proposal(phase, "Ohne Thema")

    expect(public_themes).to be_any
    expect(public_themes.themes.map { [it.title, it.statements_count, it.people_count] })
      .to eq([["Hitze", 4, 4], ["Schatten", 3, 1], ["Sitzen", 1, 1]])
    expect(public_themes).to have_attributes(statements_count: 8, contributions_count: 8)
  end

  it "knows no theme that is not approved" do
    theme.withdraw_approval!
    read_proposal(phase, "Baum", theme: theme)

    expect(public_themes).not_to be_any
    expect(public_themes.themes).to be_empty
    expect(public_themes.statements_count).to eq(0)
  end

  it "leaves out what came after the approval until the theme is approved again" do
    read_proposal(phase, "Baum", theme: theme, description: "Bäume")
    read_proposal(phase, "Segel", theme: theme, description: "Sonnensegel")
    statement("Segel").update!(assigned_at: 5.minutes.from_now)

    expect(quotes).to eq(["Bäume"])
    expect(public_themes.themes.sole).to have_attributes(statements_count: 1, people_count: 1)

    theme.update!(approved_at: 10.minutes.from_now)
    expect(EvaluationStatements::PublicThemes.new(phase).statements_count).to eq(2)
  end

  it "leaves out dismissed statements and contributions that no longer count or were edited" do
    kept, hidden, retired, edited, discarded = %w[Bleibt Verborgen Zurück Geändert Verworfen].map do |text|
      read_proposal(phase, text, theme: theme, description: text)
    end
    hidden.hide
    retired.update_columns(retired_at: Time.current)
    edited.update!(description: "Etwas anderes")
    discarded.evaluation_sources.sole.evaluation_statements.sole.update!(dismissed_at: Time.current)

    expect(quotes).to eq(["Bleibt"])
    expect(public_themes.themes.sole.passages.sole.contribution).to eq(kept)

    kept.destroy!
    expect(EvaluationStatements::PublicThemes.new(phase)).not_to be_any
  end

  it "is empty once every contribution of its themes was edited" do
    read_proposal(phase, "Baum", theme: theme).update!(description: "Etwas anderes")

    expect(public_themes).not_to be_any
    expect(public_themes.themes).to be_empty
  end

  it "gives out an answer only once it is published" do
    theme.update!(response: "Wir pflanzen.")
    read_proposal(phase, "Baum", theme: theme)
    expect(public_themes.themes.sole.response).to be_nil

    theme.publish_response!
    expect(EvaluationStatements::PublicThemes.new(phase).themes.sole.response).to eq("Wir pflanzen.")
  end

  it "does not count a contribution of another phase" do
    other = create(:proposal_phase, active: true)
    read_proposal(phase, "Baum", theme: theme).update!(projekt_phase: other)

    expect(public_themes).not_to be_any
    expect(EvaluationStatements::PublicThemes.new(other)).not_to be_any
  end
end
