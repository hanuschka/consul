require "rails_helper"

describe Adm::Valuation::BudgetInvestmentPolicy do
  let(:valuator) { create(:valuator) }
  let(:investment) { create(:budget_investment) }

  def assign(investment, valuator)
    Budget::ValuatorAssignment.create!(investment: investment, valuator: valuator)
  end

  def assign_group(investment, member)
    group = ValuatorGroup.create!(name: "Building office")
    member.update!(valuator_group: group)
    Budget::ValuatorGroupAssignment.create!(investment: investment, valuator_group: group)
  end

  def switch_budgets(on)
    set_setting("feature.budgets", on ? "true" : nil)
    set_setting("process.budgets", on ? "true" : nil)
  end

  before { switch_budgets(true) }

  describe "#index?" do
    it "is true for a valuator and an administrator while budgets are switched on" do
      expect(described_class.new(valuator.user, Budget::Investment).index?).to be true
      expect(described_class.new(create(:administrator).user, Budget::Investment).index?).to be true
    end

    it "is false for everyone while budgets are switched off" do
      switch_budgets(false)

      expect(described_class.new(valuator.user, Budget::Investment).index?).to be false
      expect(described_class.new(create(:administrator).user, Budget::Investment).index?).to be false
    end

    it "is false for a super projekt manager" do
      expect(described_class.new(create(:projekt_manager, :manage_all).user, Budget::Investment).index?).to be false
    end
  end

  describe "#update?" do
    it "is true for a valuator assigned to the investment" do
      assign(investment, valuator)

      expect(described_class.new(valuator.user, investment).update?).to be true
    end

    it "is true for a member of a valuator group assigned to the investment" do
      assign_group(investment, valuator)

      expect(described_class.new(valuator.user, investment).update?).to be true
    end

    it "is false for a valuator not assigned to the investment" do
      expect(described_class.new(valuator.user, investment).update?).to be false
    end

    it "is true for an administrator" do
      expect(described_class.new(create(:administrator).user, investment).update?).to be true
    end
  end

  describe "Scope" do
    def resolved_for(user)
      described_class::Scope.new(user, Budget::Investment).resolve
    end

    it "lists the investments assigned to a valuator in a running budget" do
      assign(investment, valuator)

      expect(resolved_for(valuator.user)).to include(investment)
    end

    it "lists the investments assigned to the group of a valuator, each one once" do
      assign_group(investment, valuator)
      assign(investment, valuator)

      expect(resolved_for(valuator.user).to_a).to eq [investment]
    end

    it "does not list investments assigned to another group" do
      assign_group(investment, create(:valuator))

      expect(resolved_for(valuator.user)).not_to include(investment)
    end

    it "does not list investments assigned to another valuator" do
      assign(investment, create(:valuator))

      expect(resolved_for(valuator.user)).not_to include(investment)
    end

    it "lists an assigned investment whether or not it is marked as visible to valuators" do
      investment.update_column(:visible_to_valuators, false)
      assign(investment, valuator)

      expect(resolved_for(valuator.user)).to include(investment)
    end

    it "does not list assigned investments once the projekt is no longer running" do
      assign(investment, valuator)
      investment.budget.projekt_phase.projekt.update_column(:activated, false)

      expect(resolved_for(valuator.user)).not_to include(investment)
    end

    it "lists investments of running budgets for an administrator" do
      expect(resolved_for(create(:administrator).user)).to include(investment)
    end

    it "lists nothing for a citizen" do
      investment

      expect(resolved_for(create(:user))).to be_empty
    end
  end
end
