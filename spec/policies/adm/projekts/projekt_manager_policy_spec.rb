require "rails_helper"

describe Adm::Projekts::ProjektManagerPolicy do
  let(:administrator) { create(:administrator).user }
  let(:super_manager) { create(:projekt_manager, :manage_all).user }
  let(:managing_manager) do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, :manage, projekt_manager: manager)
    manager.user
  end
  let(:citizen) { create(:user) }
  let(:record) { create(:projekt_manager) }

  def policy_for(user, record)
    described_class.new(user, record)
  end

  describe "#index?" do
    it "is true for an administrator" do
      expect(policy_for(administrator, ProjektManager).index?).to be true
    end

    it "is true for a super projekt manager" do
      expect(policy_for(super_manager, ProjektManager).index?).to be true
    end

    it "is false for a projekt manager with 'manage' on a projekt" do
      expect(policy_for(managing_manager, ProjektManager).index?).to be false
    end

    it "is false for a citizen" do
      expect(policy_for(citizen, ProjektManager).index?).to be_falsey
    end
  end

  %i[create? update? destroy?].each do |action|
    describe "##{action}" do
      it "is true for an administrator" do
        expect(policy_for(administrator, record).public_send(action)).to be true
      end

      it "is false for a super projekt manager" do
        expect(policy_for(super_manager, record).public_send(action)).to be false
      end

      it "is false for a projekt manager with 'manage' on a projekt" do
        expect(policy_for(managing_manager, record).public_send(action)).to be false
      end

      it "is false for a citizen" do
        expect(policy_for(citizen, record).public_send(action)).to be false
      end
    end
  end

  describe "Scope" do
    def resolved_for(user)
      described_class::Scope.new(user, ProjektManager).resolve
    end

    it "lists every projekt manager for an administrator" do
      expect(resolved_for(administrator)).to include(record)
    end

    it "lists every projekt manager for a super projekt manager" do
      expect(resolved_for(super_manager)).to include(record)
    end

    it "lists nothing for a projekt manager with 'manage' on a projekt" do
      expect(resolved_for(managing_manager)).to be_empty
    end

    it "lists nothing for a citizen" do
      expect(resolved_for(citizen)).to be_empty
    end
  end
end
