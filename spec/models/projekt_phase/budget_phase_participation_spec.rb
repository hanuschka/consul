require "rails_helper"
require "cancan/matchers"

describe ProjektPhase::BudgetPhase, "participation" do
  let(:citizen) { create(:user) }
  let(:budget) { create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).reload.budget }
  let(:phase) { budget.projekt_phase }

  def in_stage(kind)
    allow_any_instance_of(Budget).to receive(:current_phase) { |budget| budget.phases.public_send(kind) }
  end

  def with_setting(key, value)
    phase.settings.find_by!(key: key).update!(value: value)
    ProjektPhase.find(phase.id)
  end

  def project_manager_of(projekt)
    user = create(:user)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, projekt: projekt, projekt_manager: manager, permissions: ["manage"])
    user
  end

  def new_investment
    current_budget = Budget.find(budget.id)
    Budget::Investment.new(budget: current_budget, heading: current_budget.heading)
  end

  describe "submitting" do
    it "is open to citizens while proposals are being submitted" do
      in_stage("accepting")

      expect(Ability.new(citizen)).to be_able_to(:create, new_investment)
    end

    it "is closed to citizens once the review has started" do
      in_stage("reviewing")

      expect(Ability.new(citizen)).not_to be_able_to(:create, new_investment)
    end

    it "stays open to project managers during the review" do
      in_stage("reviewing")

      expect(Ability.new(project_manager_of(phase.projekt))).to be_able_to(:create, new_investment)
    end

    it "is closed to citizens when users may not submit proposals" do
      in_stage("accepting")
      with_setting("feature.resource.users_can_create_investment_proposals", "")

      expect(Ability.new(citizen)).not_to be_able_to(:create, new_investment)
    end

    it "is closed once the user reached the per-user limit" do
      limited = with_setting("option.resource.max_submissions_per_user", "1")
      create(:budget_investment, heading: budget.heading, author: citizen)

      expect(limited.permission_problem(citizen, location: :new_button_component))
        .to eq(:submissions_limit_exceeded)
    end
  end

  describe "editing and deleting own proposals" do
    let(:investment) { create(:budget_investment, heading: budget.heading, author: citizen) }

    it "allows editing while proposals are submitted and feasibility is undecided" do
      in_stage("accepting")

      expect(Ability.new(citizen)).to be_able_to(:edit, investment)
    end

    it "no longer allows editing during the review" do
      in_stage("reviewing")

      expect(Ability.new(citizen)).not_to be_able_to(:edit, investment)
    end

    it "allows deleting during submission and review, but not later" do
      in_stage("reviewing")
      expect(Ability.new(citizen)).to be_able_to(:destroy, investment)

      in_stage("selecting")
      expect(Ability.new(citizen)).not_to be_able_to(:destroy, Budget::Investment.find(investment.id))
    end
  end

  describe "supporting" do
    let(:investment) { create(:budget_investment, heading: budget.heading) }

    it "is possible for a citizen who meets the restrictions during the support stage" do
      in_stage("selecting")

      expect(investment.reason_for_not_being_selectable_by(citizen)).to be_nil
    end

    it "is not possible outside the support stage" do
      in_stage("accepting")

      expect(investment.reason_for_not_being_selectable_by(citizen)).to eq(:no_selecting_allowed)
    end

    it "is not possible for a user the phase restrictions exclude" do
      in_stage("selecting")
      phase.update!(user_status: "verified")

      expect(Budget::Investment.find(investment.id).reason_for_not_being_selectable_by(citizen))
        .to eq(:not_verified)
    end

    it "is possible conditionally for unverified users when conditional voting is on" do
      in_stage("selecting")
      phase.update!(user_status: "verified")
      with_setting("feature.resource.conditional_voting", "active")

      expect(Budget::Investment.find(investment.id).reason_for_not_being_selectable_by(citizen)).to be_nil
    end

    it "is not possible once the per-user support limit is reached" do
      in_stage("selecting")
      with_setting("option.resource.max_supports_per_user", "1")
      create(:budget_investment, heading: budget.heading).register_selection(citizen)

      expect(Budget::Investment.find(investment.id).reason_for_not_being_selectable_by(citizen))
        .to eq(:supports_limit_exceeded)
    end
  end

  describe "voting with the ballot" do
    let(:investment) { create(:budget_investment, heading: budget.heading, selected: true, price: 100) }
    let(:ballot) { Budget::Ballot.create!(user: citizen, budget: budget) }

    it "accepts a selected proposal during the voting stage" do
      in_stage("balloting")

      expect(investment.reason_for_not_being_ballotable_by(citizen, ballot)).to be_nil
    end

    it "does not accept a proposal that was not selected" do
      in_stage("balloting")
      investment.update_column(:selected, false)

      expect(Budget::Investment.find(investment.id).reason_for_not_being_ballotable_by(citizen, ballot))
        .to eq(:not_selected)
    end

    it "does not accept votes outside the voting stage" do
      in_stage("selecting")

      expect(investment.reason_for_not_being_ballotable_by(citizen, ballot)).to eq(:no_ballots_allowed)
    end

    it "does not accept a proposal whose price exceeds what is left of the budget" do
      in_stage("balloting")
      investment.update_column(:price, budget.heading.price + 1)

      expect(Budget::Investment.find(investment.id).reason_for_not_being_ballotable_by(citizen, ballot))
        .to eq(:not_enough_money)
    end

    it "does not accept votes from a user the phase restrictions exclude" do
      in_stage("balloting")
      phase.update!(user_status: "verified")

      expect(Budget::Investment.find(investment.id).reason_for_not_being_ballotable_by(citizen, ballot))
        .to eq(:not_verified)
    end

    it "lets only administrators and booth managers change ballots while ballots are reviewed" do
      in_stage("reviewing_ballots")
      line = Budget::Ballot::Line.new(ballot: ballot, investment: investment, budget: budget)

      expect(Ability.new(create(:administrator).user)).to be_able_to(:create, line)
      expect(Ability.new(citizen)).not_to be_able_to(:create, line)
    end
  end

  describe "results" do
    it "are hidden from citizens until the budget is finished" do
      in_stage("balloting")
      budget.update!(results_enabled: true)

      expect(Ability.new(citizen)).not_to be_able_to(:read_results, budget)
    end

    it "are visible to citizens once the budget is finished and results are switched on" do
      in_stage("finished")
      budget.update!(results_enabled: true)

      expect(Ability.new(citizen)).to be_able_to(:read_results, Budget.find(budget.id))
    end

    it "stay hidden after the end while results are switched off" do
      in_stage("finished")

      expect(Ability.new(citizen)).not_to be_able_to(:read_results, budget)
    end
  end

  describe "commenting" do
    let(:investment) { create(:budget_investment, heading: budget.heading) }

    it "is allowed for a citizen who meets the restrictions" do
      expect(investment.comments_allowed?(citizen)).to be true
    end

    it "is not allowed on a proposal found unfeasible once the valuation is finished" do
      investment.update_columns(feasibility: "unfeasible", valuation_finished: true)

      expect(Budget::Investment.find(investment.id).comments_allowed?(citizen)).to be false
    end
  end
end
