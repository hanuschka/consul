require "rails_helper"

describe Adm::Projekts::ProjektManagerAssignmentPolicy do
  let(:projekt) { create(:projekt) }
  let(:assignment) { create(:projekt_manager_assignment, :moderate, projekt: projekt) }

  def manager_with(permission, on:)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, permission, projekt: on, projekt_manager: manager)
    manager.user
  end

  def policy_for(user)
    described_class.new(user, assignment)
  end

  describe "#update?" do
    it "is true for an administrator" do
      expect(policy_for(create(:administrator).user).update?).to be true
    end

    it "is true for a super projekt manager" do
      expect(policy_for(create(:projekt_manager, :manage_all).user).update?).to be true
    end

    it "is true for a projekt manager with 'manage' on the assignment's projekt" do
      expect(policy_for(manager_with(:manage, on: projekt)).update?).to be true
    end

    it "is false for a projekt manager with 'manage' on another projekt" do
      expect(policy_for(manager_with(:manage, on: create(:projekt))).update?).to be false
    end

    it "is false for a projekt manager with only 'moderate' on the assignment's projekt" do
      expect(policy_for(manager_with(:moderate, on: projekt)).update?).to be false
    end

    it "is false for a citizen" do
      expect(policy_for(create(:user)).update?).to be false
    end
  end
end
