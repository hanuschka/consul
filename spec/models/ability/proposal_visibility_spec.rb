require "rails_helper"
require "cancan/matchers"

# The share page and the map popup of a proposal that still waits for an admin
# to accept it. Its show page stays readable and redirects on its own.
describe Ability, "proposal visibility" do
  let(:pending_proposal) { create(:proposal, admin_accepted: false) }

  it "keeps a pending proposal from other visitors" do
    [nil, create(:user)].each do |user|
      expect(Ability.new(user)).not_to be_able_to(:share, pending_proposal)
      expect(Ability.new(user)).not_to be_able_to(:json_data, pending_proposal)
    end
  end

  it "opens a pending proposal to its author and to staff" do
    [pending_proposal.author, create(:moderator).user, create(:administrator).user].each do |user|
      expect(Ability.new(user)).to be_able_to(:share, pending_proposal)
      expect(Ability.new(user)).to be_able_to(:json_data, pending_proposal)
    end
  end

  it "lets only the author support a pending proposal among citizens" do
    [create(:user), create(:user, guest: true)].each do |user|
      expect(Ability.new(user)).not_to be_able_to(:vote, pending_proposal)
      expect(Ability.new(user)).not_to be_able_to(:unvote, pending_proposal)
    end
    expect(Ability.new(pending_proposal.author)).to be_able_to(:vote, pending_proposal)
  end

  it "opens an accepted proposal to everybody" do
    accepted_proposal = create(:proposal)

    expect(Ability.new(nil)).to be_able_to(:share, accepted_proposal)
    expect(Ability.new(nil)).to be_able_to(:json_data, accepted_proposal)
  end
end
