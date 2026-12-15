require "rails_helper"

# A proposal of a moderated phase waits for an admin to accept it. Its own page
# and actions stay with its author and staff; lists leave it out for everybody.
describe "Proposals waiting for admin acceptance" do
  let(:projekt_phase) { create(:proposal_phase, active: true) }
  let(:accepted_proposal) do
    create(:proposal, projekt_phase: projekt_phase, title: "Benches in the park")
  end
  let(:pending_proposal) do
    create(:proposal, projekt_phase: projekt_phase, title: "Benches by the river", admin_accepted: false)
  end

  describe "#pending_acceptance_hidden_from?" do
    it "hides a pending proposal from visitors and other users" do
      expect(pending_proposal.pending_acceptance_hidden_from?(nil)).to be(true)
      expect(pending_proposal.pending_acceptance_hidden_from?(create(:user))).to be(true)
      expect(accepted_proposal.pending_acceptance_hidden_from?(nil)).to be(false)
    end

    it "shows a pending proposal to its author and to staff" do
      projekt_manager =
        create(:projekt_manager_assignment, :manage, projekt: projekt_phase.projekt).projekt_manager.user
      users = [
        pending_proposal.author,
        create(:administrator).user,
        create(:moderator).user,
        projekt_manager
      ]

      users.each do |user|
        expect(pending_proposal.pending_acceptance_hidden_from?(user)).to be(false)
      end
    end
  end

  it "leaves a pending proposal out of the related contents" do
    proposal = create(:proposal)
    RelatedContent.create!(parent_relationable: proposal, child_relationable: accepted_proposal, author: create(:user))
    RelatedContent.create!(parent_relationable: proposal, child_relationable: pending_proposal, author: create(:user))

    expect(proposal.relationed_contents).to eq([accepted_proposal])
  end

  it "leaves a pending proposal out of the proposal feed" do
    projekt_phase.projekt.update!(total_duration_start: 1.month.ago, total_duration_end: 1.month.from_now)
    accepted_proposal
    pending_proposal

    expect(Widget::Feed.new(kind: "proposals").proposals).to eq([accepted_proposal])
  end

  it "leaves a pending proposal out of the summary" do
    Tag.create!(name: "Benches", kind: "category")
    accepted_proposal
    pending_proposal

    expect(Proposal.for_summary["Benches"]).to eq([accepted_proposal])
  end
end
