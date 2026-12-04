require "rails_helper"

describe CommentsHelper do
  describe "#comment_sheet?" do
    it "is the look of every module that shows its comments through the shared block" do
      [Proposal.new, Idea.new, DeficiencyReport.new, Budget::Investment.new, Poll.new, Topic.new, Projekt.new,
       ProjektPhase::CommentPhase.new, ProjektQuestion.new].each do |commentable|
        expect(helper.comment_sheet?(commentable)).to be(true), commentable.class.name
      end
    end

    it "leaves the text participation with its own comment views" do
      [Legislation::Question.new, Legislation::Annotation.new, Legislation::Proposal.new].each do |commentable|
        expect(helper.comment_sheet?(commentable)).to be(false), commentable.class.name
      end
    end
  end

  describe "#sheet_comment?" do
    let(:investment) { Budget::Investment.new }

    it "is the look of a public comment" do
      expect(helper.sheet_comment?(Comment.new(commentable: investment))).to be true
    end

    it "leaves the internal comments of the valuation in the frame of the backend" do
      expect(helper.sheet_comment?(Comment.new(commentable: investment, valuation: true))).to be false
    end
  end
end
