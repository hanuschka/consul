require "rails_helper"

describe Comments::SheetVotesComponent, type: :component do
  let(:user) { create(:user) }
  let(:comment) { create(:comment, commentable: create(:proposal)) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(user)
    allow_any_instance_of(Comments::SheetVotesComponent).to receive(:allow_downvoting?).and_return(false)
  end

  it "shows the approval as a pill with its count" do
    render_inline(Comments::SheetVotesComponent.new(comment))

    expect(page).to have_css(".dt-comment-votes form button.dt-comment-vote.-up[aria-pressed='false']", text: "0")
    expect(page).to have_css(".dt-comment-vote.-up .show-for-sr", text: I18n.t("votes.agree"))
    expect(page).not_to have_css(".dt-comment-vote.-down")
    expect(page).not_to have_css(".dt-comment-vote.-on")
  end

  it "offers the rejection where the project allows it" do
    allow_any_instance_of(Comments::SheetVotesComponent).to receive(:allow_downvoting?).and_return(true)

    render_inline(Comments::SheetVotesComponent.new(comment))

    expect(page).to have_css("button.dt-comment-vote.-down[aria-pressed='false']", text: "0")
    expect(page).to have_css(".dt-comment-vote.-down .show-for-sr", text: I18n.t("votes.disagree"))
  end

  it "marks the side the visitor took" do
    comment.vote_by(voter: user, vote: "yes")

    render_inline(Comments::SheetVotesComponent.new(comment.reload))

    expect(page).to have_css("button.dt-comment-vote.-up.-on[aria-pressed='true']", text: "1")
  end

  it "leaves the counts to read for visitors who may not rate" do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)

    render_inline(Comments::SheetVotesComponent.new(comment))

    expect(page).to have_css("button.dt-comment-vote.-up[disabled]", text: "0")
  end
end
