require "rails_helper"

describe "Commenting on a proposal", type: :system do
  let(:user) { create(:user) }
  let(:phase) { create(:proposal_phase, active: true) }
  let(:proposal) { create(:proposal, projekt_phase: phase) }

  before { login_as(user) }

  it "adds a comment and a reply without reloading the page" do
    visit proposal_path(proposal)

    fill_in "comment-body-proposal_#{proposal.id}", with: "Root comment"
    click_button I18n.t("comments_helper.comment_button")

    expect(page).to have_css("div.comment", text: "Root comment")
    root = proposal.comments.sole
    expect(root).to have_attributes(body: "Root comment", user: user, parent: nil)

    within("#comment_#{root.id}") do
      find("button.js-add-comment-link").click
      fill_in "comment-body-comment_#{root.id}", with: "A reply"
      click_button I18n.t("comments_helper.reply_button")
    end

    expect(page).to have_css("#comment_#{root.id} .comment-list div.comment", text: "A reply")
    expect(root.children.sole).to have_attributes(body: "A reply", user: user)
  end
end
