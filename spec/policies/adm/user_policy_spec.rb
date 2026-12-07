require "rails_helper"

describe Adm::UserPolicy do
  describe "permissions" do
    let(:administrator) { create(:administrator).user }
    let(:super_manager) { create(:projekt_manager, :manage_all).user }
    let(:moderator) { create(:moderator).user }
    let(:citizen) { create(:user) }
    let(:record) { create(:user) }

    %i[index? edit? update? verify? unverify? audits? destroy?].each do |action|
      it "allows #{action} for an administrator only" do
        expect(Adm::UserPolicy.new(administrator, record).public_send(action)).to be true
        expect(Adm::UserPolicy.new(super_manager, record).public_send(action)).to be false
        expect(Adm::UserPolicy.new(moderator, record).public_send(action)).to be false
        expect(Adm::UserPolicy.new(citizen, record).public_send(action)).to be false
      end
    end
  end

  describe "Scope" do
    let(:administrator) { create(:administrator).user }

    def resolved
      Adm::UserPolicy::Scope.new(administrator, User).resolve
    end

    it "includes confirmed accounts" do
      expect(resolved).to include(create(:user))
    end

    it "includes accounts that never confirmed their email" do
      expect(resolved).to include(create(:user, :unconfirmed))
    end

    it "includes hidden accounts" do
      expect(resolved).to include(create(:user, hidden_at: Time.current))
    end

    it "excludes guest accounts" do
      expect(resolved).not_to include(create(:user, guest: true))
    end

    it "excludes erased accounts" do
      erased = create(:user)
      erased.erase("spec")

      expect(resolved).not_to include(erased)
    end
  end
end
