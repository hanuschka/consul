require "rails_helper"

describe Adm::AdministratorPolicy do
  let(:record) { create(:administrator) }

  %i[index? create? destroy?].each do |action|
    describe "##{action}" do
      it "is true for an administrator" do
        expect(described_class.new(create(:administrator).user, record).public_send(action)).to be true
      end

      it "is false for a super projekt manager" do
        expect(described_class.new(create(:projekt_manager, :manage_all).user, record).public_send(action)).to be false
      end

      it "is false for a moderator" do
        expect(described_class.new(create(:moderator).user, record).public_send(action)).to be false
      end

      it "is false for a citizen" do
        expect(described_class.new(create(:user), record).public_send(action)).to be false
      end
    end
  end
end
