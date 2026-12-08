require "rails_helper"

describe Adm::Moderation::UserPolicy do
  let(:moderator) { create(:moderator).user }
  let(:administrator) { create(:administrator).user }
  let(:citizen) { create(:user) }

  describe "#index?" do
    it "is true for a moderator and an administrator" do
      expect(described_class.new(moderator, User).index?).to be true
      expect(described_class.new(administrator, User).index?).to be true
    end

    it "is false for a super projekt manager" do
      expect(described_class.new(create(:projekt_manager, :manage_all).user, User).index?).to be false
    end

    it "is false for a citizen" do
      expect(described_class.new(citizen, User).index?).to be false
    end
  end

  %i[block? hide?].each do |action|
    describe "##{action}" do
      it "is true for a moderator acting on another user" do
        expect(described_class.new(moderator, citizen).public_send(action)).to be true
      end

      it "is true for an administrator acting on another user" do
        expect(described_class.new(administrator, citizen).public_send(action)).to be true
      end

      it "is false for a moderator acting on themselves" do
        expect(described_class.new(moderator, moderator).public_send(action)).to be false
      end

      it "is false for an administrator acting on themselves" do
        expect(described_class.new(administrator, administrator).public_send(action)).to be false
      end

      it "is false for a super projekt manager" do
        expect(described_class.new(create(:projekt_manager, :manage_all).user, citizen).public_send(action)).to be false
      end
    end
  end
end
