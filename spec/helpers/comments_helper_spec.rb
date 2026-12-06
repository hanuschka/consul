require "rails_helper"

describe CommentsHelper do
  describe "#comment_sheet?" do
    it "is the look of every module that shows its comments through the shared block" do
      [Proposal.new, Idea.new, DeficiencyReport.new, Budget::Investment.new, Poll.new, Topic.new, Projekt.new,
       ProjektPhase::CommentPhase.new, ProjektQuestion.new].each do |commentable|
        expect(helper.comment_sheet?(commentable)).to be(true), commentable.class.name
      end
    end

    # The passages of the text participation show their comments in the platform's look
    # (galerie/textbeteiligung, 06.12.2026).
    it "is the look of the comments on a passage of a text on the project page" do
      expect(helper.comment_sheet?(Legislation::Annotation.new)).to be true
    end

    it "leaves the comments on a passage on the pages of the old design under /legislation" do
      allow(helper).to receive(:controller_path).and_return("legislation/annotations")

      expect(helper.comment_sheet?(Legislation::Annotation.new)).to be false

      helper.request.headers["X-Dt-Text"] = "1"
      expect(helper.comment_sheet?(Legislation::Annotation.new)).to be true
    end

    it "leaves the rest of the text participation with its own comment views" do
      [Legislation::Question.new, Legislation::Proposal.new].each do |commentable|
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
