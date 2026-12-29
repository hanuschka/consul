require "rails_helper"

describe EvaluationSource do
  def evaluated(contribution, phase)
    source = phase.evaluation_sources.create!(source: contribution, status: :done)
    source.evaluation_statements.create!(start_pos: 0, end_pos: 5, label: "Mehr Schatten", kind: :solution)
    source
  end

  describe "deleting the contribution" do
    it "takes the statements of a proposal along" do
      proposal = create(:proposal)
      evaluated(proposal, proposal.projekt_phase)

      expect { proposal.destroy! }.to change { [EvaluationSource.count, EvaluationStatement.count] }
        .from([1, 1]).to([0, 0])
    end

    it "takes the statements of a budget investment along" do
      investment = create(:budget_investment)
      evaluated(investment, create(:budget_phase))

      expect { investment.destroy! }.to change { [EvaluationSource.count, EvaluationStatement.count] }
        .from([1, 1]).to([0, 0])
    end

    it "takes the statements of a comment along" do
      phase = create(:comment_phase)
      comment = create(:comment, commentable: phase)
      evaluated(comment, phase)

      expect { comment.destroy! }.to change { [EvaluationSource.count, EvaluationStatement.count] }
        .from([1, 1]).to([0, 0])
    end

    it "takes everything along when the phase goes" do
      phase = create(:proposal_phase)
      proposal = create(:proposal, projekt_phase: phase)
      theme = phase.evaluation_themes.create!(title: "Spielplatz")
      evaluated(proposal, phase).evaluation_statements.sole.update!(evaluation_theme: theme)

      ProjektPhase.find(phase.id).destroy!

      expect([EvaluationSource.count, EvaluationStatement.count, EvaluationTheme.count]).to eq([0, 0, 0])
    end
  end

  it "exists once per contribution, also at database level" do
    proposal = create(:proposal)
    evaluated(proposal, proposal.projekt_phase)
    second = proposal.projekt_phase.evaluation_sources.build(source: proposal)

    expect(second).not_to be_valid
    expect { second.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "leaves the statement unassigned when its theme is deleted" do
    proposal = create(:proposal)
    statement = evaluated(proposal, proposal.projekt_phase).evaluation_statements.sole
    theme = proposal.projekt_phase.evaluation_themes.create!(title: "Spielplatz")
    statement.update!(evaluation_theme: theme)

    theme.destroy!

    expect(statement.reload.evaluation_theme).to be_nil
  end

  it "does not copy the state of a run with the phase" do
    expect(Projekts::Copying::PhaseCopier::EXCLUDED_COLUMNS).to include(
      "evaluation_statements_status",
      "evaluation_statements_run",
      "evaluation_statements_active_at",
      "evaluation_statements_finished_at",
      "evaluation_statements_restart"
    )
  end
end
