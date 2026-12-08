require "rails_helper"
require "cancan/matchers"

describe Ability, "budget management" do
  let!(:budget) { create(:budget) }
  let!(:other_budget) { create(:budget) }

  def manager_of(projekt)
    create(:projekt_manager_assignment, :manage, projekt: projekt).projekt_manager.user
  end

  def in_balloting(budget)
    budget.update!(published: true)
    budget.phases.where.not(kind: "balloting").update_all(enabled: false)
    budget.phases.find_by(kind: "balloting").update_columns(starts_at: 1.day.ago, ends_at: 1.month.from_now)
    budget.reload
  end

  describe "a manager of the budget's project" do
    let(:ability) { Ability.new(manager_of(budget.projekt)) }

    it "may publish the budget while drafting" do
      expect(ability).to be_able_to(:publish, budget)
    end

    it "may calculate the winners and see the results and stats early" do
      in_balloting(budget)

      expect(ability).to be_able_to(:calculate_winners, budget)
      expect(ability).to be_able_to(:recalculate_winners, budget)
      expect(ability).to be_able_to(:read_results, budget)
      expect(ability).to be_able_to(:read_stats, budget)
    end
  end

  describe "a manager of another project" do
    let(:ability) { Ability.new(manager_of(budget.projekt)) }

    it "may not publish the budget" do
      expect(ability).not_to be_able_to(:publish, other_budget)
    end

    it "may not calculate the winners nor see the results and stats early" do
      in_balloting(other_budget)

      expect(ability).not_to be_able_to(:calculate_winners, other_budget)
      expect(ability).not_to be_able_to(:recalculate_winners, other_budget)
      expect(ability).not_to be_able_to(:read_results, other_budget)
      expect(ability).not_to be_able_to(:read_stats, other_budget)
    end
  end

  describe "a manager responsible for all projects" do
    let(:ability) { Ability.new(create(:projekt_manager, :manage_all).user) }

    it "may publish any budget and calculate its winners" do
      expect(ability).to be_able_to(:publish, other_budget)

      in_balloting(other_budget)

      expect(ability).to be_able_to(:calculate_winners, other_budget)
      expect(ability).to be_able_to(:read_results, other_budget)
    end
  end
end
