require "rails_helper"
require "cancan/matchers"

describe ProjektPhase::CommentPhase, "participation" do
  let(:citizen) { create(:user) }
  let(:phase) do
    create(:comment_phase, active: true, user_status: "registered")
  end

  def project_manager_of(projekt)
    user = create(:user)
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
    user
  end

  describe "who may comment" do
    it "lets a citizen who meets the restrictions comment while the phase is running" do
      expect(phase.comments_allowed?(citizen)).to be true
    end

    it "does not let anyone without an account comment" do
      expect(phase.comments_allowed?(nil)).to be false
    end

    it "does not let a citizen comment once the phase has ended" do
      phase.update!(end_date: 1.day.ago)

      expect(ProjektPhase.find(phase.id).comments_allowed?(citizen)).to be false
    end

    it "does not let a citizen the restrictions exclude comment" do
      phase.update!(user_status: "verified")

      expect(ProjektPhase.find(phase.id).comments_allowed?(citizen)).to be false
    end

    it "always lets administrators and project managers comment, even after the end" do
      phase.update!(end_date: 1.day.ago)
      ended = ProjektPhase.find(phase.id)

      expect(ended.comments_allowed?(create(:administrator).user)).to be true
      expect(ended.comments_allowed?(project_manager_of(phase.projekt))).to be true
    end

    it "lets guests comment in a guest phase" do
      phase.update!(user_status: "guest")

      expect(ProjektPhase.find(phase.id).comments_allowed?(build(:user, guest: true))).to be true
    end
  end

  describe "what a citizen may do with comments" do
    let(:own_comment) { create(:comment, commentable: phase, user: citizen) }
    let(:other_comment) { create(:comment, commentable: phase) }

    it "lets them write, answer and rate comments while they may comment" do
      ability = Ability.new(citizen)

      expect(ability).to be_able_to(:create, Comment.new(commentable: phase))
      expect(ability).to be_able_to(:vote, other_comment)
    end

    it "does not let them write or rate once the phase has ended" do
      phase.update!(end_date: 1.day.ago)
      ability = Ability.new(citizen)

      expect(ability).not_to be_able_to(:create, Comment.new(commentable: ProjektPhase.find(phase.id)))
      expect(ability).not_to be_able_to(:vote, Comment.find(other_comment.id))
    end

    it "lets them hide their own comment but nobody else's" do
      ability = Ability.new(citizen)

      expect(ability).to be_able_to(:hide, own_comment)
      expect(ability).not_to be_able_to(:hide, other_comment)
    end

    it "lets them report other people's comments but not their own" do
      ability = Ability.new(citizen)

      expect(ability).to be_able_to(:flag, other_comment)
      expect(ability).not_to be_able_to(:flag, own_comment)
    end
  end
end
