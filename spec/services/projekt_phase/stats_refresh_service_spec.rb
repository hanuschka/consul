require "rails_helper"

describe ProjektPhase::StatsRefreshService do
  let(:phase) { create(:proposal_phase, active: true) }
  let!(:proposal) { create(:proposal, projekt_phase: phase) }

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

  it "computes the stats of a phase that was never refreshed" do
    described_class.new.call

    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
    expect(phase.stats_refreshed_at).to be_present
  end

  it "leaves a phase alone when nothing changed since the last refresh" do
    phase.update!(stats: { "marker" => 1 }, stats_refreshed_at: 1.minute.from_now)

    described_class.new.call

    expect(phase.reload.stats).to eq("marker" => 1)
  end

  it "refreshes a phase when a proposal changed after the last refresh" do
    phase.update!(stats: { "marker" => 1 }, stats_refreshed_at: 1.hour.ago)
    proposal.update!(title: "Changed title")

    described_class.new.call

    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
    expect(phase.stats).not_to have_key("marker")
  end

  it "refreshes a comment phase when its number of commenters changed" do
    comment_phase = create(:comment_phase, active: true)
    create(:comment, commentable: comment_phase)
    comment_phase.update!(stats: { "participants_count" => 0 }, stats_refreshed_at: 1.minute.from_now)

    described_class.new.call

    expect(comment_phase.reload.stats).to include("participants_count" => 1)
  end

  it "refreshes the evaluation row of a phase whose evaluation is completed" do
    evaluation = phase.projekt.create_projekt_evaluation!(status: :completed)
    row = evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :completed,
                                                       data: { "evaluation_summary" => "Kept summary" })

    described_class.new.call

    expect(row.reload.data).to include("evaluation_summary" => "Kept summary", "phase_id" => phase.id)
    expect(row.data["full_stats"]).to be_present
    expect(phase.reload.stats).to include("visible_proposals_count" => 1)
  end

  context "with a budget phase" do
    let(:budget) { create(:budget, :with_heading) }
    let(:budget_phase) { budget.projekt_phase }
    let(:online_ballot) { Budget::Ballot.create!(user: create(:user), budget: budget) }
    let(:paper_ballot) { Budget::Ballot.create!(user: create(:user), budget: budget, physical: true) }

    def selected_investments(count)
      create_list(:budget_investment, count, heading: budget.heading, feasibility: "feasible", selected: true)
    end

    def add_lines(ballot, investments)
      investments.each { |investment| expect(ballot.add_investment(investment)).to be(true) }
    end

    it "refreshes the phase with the ballots cast since the last refresh" do
      investments = selected_investments(5)
      described_class.new.call

      add_lines(online_ballot, investments.first(3))
      add_lines(paper_ballot, investments)
      described_class.new.call

      expect(budget_phase.reload.stats).to include(
        "balloting_unique_voters_count" => 2,
        "balloting_total_votes_count" => 8,
        "balloting_weighted_votes_total" => 8,
        "balloting_weighted_votes_online" => 3,
        "balloting_weighted_votes_offline" => 5
      )
    end

    it "refreshes the phase after votes were removed from a ballot" do
      investments = selected_investments(2)
      add_lines(online_ballot, investments.first(1))
      add_lines(paper_ballot, investments)
      described_class.new.call

      online_ballot.lines.first.destroy!
      described_class.new.call

      expect(budget_phase.reload.stats).to include(
        "balloting_unique_voters_count" => 1,
        "balloting_total_votes_count" => 2,
        "balloting_weighted_votes_online" => 0,
        "balloting_weighted_votes_offline" => 2
      )
    end

    it "refreshes the completed evaluation of the phase with the new ballots" do
      evaluation = budget_phase.projekt.create_projekt_evaluation!(status: :completed)
      row = evaluation.projekt_phase_evaluations.create!(projekt_phase: budget_phase, status: :completed)
      investments = selected_investments(1)
      described_class.new.call

      add_lines(online_ballot, investments)
      described_class.new.call

      segments = row.reload.data.dig("stats", "budget_segments")
      balloting = segments.find { |segment| segment["key"] == "balloting" }
      expect(balloting["metrics"]).to include({ "key" => "total_votes_count", "value" => 1 })
    end

    it "leaves the phase alone when its ballots did not change" do
      add_lines(online_ballot, selected_investments(1))
      described_class.new.call
      budget_phase.update_column(:stats, budget_phase.reload.stats.merge("marker" => 1))

      described_class.new.call

      expect(budget_phase.reload.stats).to include("marker" => 1)
    end

    it "refreshes the phase when an investment got a support after the last refresh" do
      investment = create(:budget_investment, heading: budget.heading)
      described_class.new.call

      investment.vote_by(voter: create(:user), vote: "yes")
      described_class.new.call

      expect(budget_phase.reload.stats).to include("selecting_online_votes_count" => 1)
    end
  end
end
