require "rails_helper"

describe EvaluationStatements::CollectSources do
  let(:phase) { create(:proposal_phase, active: true) }

  def proposal(description, **attributes)
    create(:proposal, projekt_phase: phase, admin_accepted: true, description: description, **attributes)
  end

  def done!(contribution)
    source = phase.evaluation_sources.find_by!(source: contribution)
    source.update!(status: :done, text_digest: EvaluationStatements::ContributionText.new(contribution).digest)
    source.evaluation_statements.create!(start_pos: 0, end_pos: 4, label: "Kurz", kind: :problem)
    source
  end

  it "collects only contributions that are published and accepted" do
    published = proposal("Mehr Bänke")
    proposal("Entwurf", published_at: nil)
    proposal("Wartet", admin_accepted: false)
    proposal("Ausgeblendet").hide

    EvaluationStatements::CollectSources.call(phase)

    expect(phase.evaluation_sources.map(&:source)).to eq([published])
    expect(phase.evaluation_sources.sole).to be_pending
  end

  it "leaves an unchanged contribution alone and queues an edited one" do
    unchanged = proposal("Mehr Bänke")
    edited = proposal("Mehr Licht")
    EvaluationStatements::CollectSources.call(phase)
    [unchanged, edited].each { done!(it) }
    edited.update!(description: "Mehr Licht am See")

    EvaluationStatements::CollectSources.call(phase)

    expect(phase.evaluation_sources.find_by!(source: unchanged)).to be_done
    expect(phase.evaluation_sources.find_by!(source: edited)).to be_pending
    expect(EvaluationSource.count).to eq(2)
  end

  it "leaves a failed contribution to the next run" do
    contribution = proposal("Mehr Bänke")
    EvaluationStatements::CollectSources.call(phase)
    phase.evaluation_sources.sole.failed!

    EvaluationStatements::CollectSources.call(phase)

    expect(phase.evaluation_sources.find_by!(source: contribution)).to be_failed
  end

  it "is done at once with a text that says nothing" do
    proposal("<p>&nbsp;</p><img src='bild.png'>")
    proposal("👍")

    EvaluationStatements::CollectSources.call(phase)

    expect(phase.evaluation_sources.map(&:status)).to eq(%w[done done])
  end

  it "drops the statements of a contribution that was emptied" do
    contribution = proposal("Mehr Bänke")
    EvaluationStatements::CollectSources.call(phase)
    done!(contribution)
    contribution.update!(description: "<p>…</p>")

    expect { EvaluationStatements::CollectSources.call(phase) }
      .to change(EvaluationStatement, :count).from(1).to(0)
  end

  it "removes the source of a contribution that is gone but keeps that of a hidden one" do
    hidden = proposal("Verborgen")
    EvaluationStatements::CollectSources.call(phase)
    done!(hidden)
    gone = phase.evaluation_sources.create!(source: hidden, field_key: "alt")
    gone.update_column(:source_id, 0)
    hidden.hide

    EvaluationStatements::CollectSources.call(phase)

    expect(EvaluationSource.pluck(:source_id)).to eq([hidden.id])
    expect(EvaluationStatement.count).to eq(1)
  end

  it "takes the source along when a contribution moves to another phase" do
    contribution = proposal("Mehr Bänke")
    EvaluationStatements::CollectSources.call(phase)
    theme = phase.evaluation_themes.create!(title: "Bänke")
    done!(contribution).evaluation_statements
      .update_all(evaluation_theme_id: theme.id, assigned_at: Time.current)
    other = create(:proposal_phase, active: true)
    contribution.update_column(:projekt_phase_id, other.id)

    EvaluationStatements::CollectSources.call(other)

    expect(EvaluationSource.sole.projekt_phase).to eq(other)
    expect(EvaluationStatement.ungrouped.count).to eq(1)
  end

  it "keeps a theme that was chosen in the new phase before its next run" do
    contribution = proposal("Mehr Bänke")
    EvaluationStatements::CollectSources.call(phase)
    other = create(:proposal_phase, active: true)
    theme = other.evaluation_themes.create!(title: "Bänke")
    done!(contribution).evaluation_statements
      .update_all(evaluation_theme_id: theme.id, assigned_at: Time.current)
    contribution.update_column(:projekt_phase_id, other.id)

    EvaluationStatements::CollectSources.call(other)

    expect(EvaluationStatement.sole.evaluation_theme).to eq(theme)
  end

  it "collects investments and comments" do
    budget_phase = create(:budget_phase, active: true)
    heading = create(:budget_heading, group: create(:budget_group, budget: budget_phase.reload.budget))
    investment = create(:budget_investment, heading: heading, description: "Mehr Licht")
    comment_phase = create(:comment_phase, active: true)
    comment = create(:comment, commentable: comment_phase, body: "Gute Idee")

    EvaluationStatements::CollectSources.call(budget_phase)
    EvaluationStatements::CollectSources.call(comment_phase)

    expect(budget_phase.evaluation_sources.sole.source).to eq(investment)
    expect(comment_phase.evaluation_sources.sole.source).to eq(comment)
  end
end
