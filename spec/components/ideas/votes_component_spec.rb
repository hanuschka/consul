require "rails_helper"

describe Ideas::VotesComponent, type: :component do
  let(:idea) { create(:idea, :accepted, votes_needed_for_success: 20) }
  let(:user) { create(:user) }

  def text(key, **options)
    I18n.t("custom.shared.support.#{key}", **options)
  end

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(user)
    idea.update_column(:cached_votes_up, 5)
  end

  describe "on a card" do
    def render_card
      render_inline(Ideas::VotesComponent.new(idea))
    end

    it "says how far the support has come and offers one button" do
      render_card

      expect(page).to have_css("#support_idea_#{idea.id}.supports.-counter:not(.-voted):not(.idea)")
      expect(page).to have_css(".dt-support-quorum:not(.-reached) .dt-support-quorum--bar[role='progressbar']" \
                               "[aria-valuemax='20'][aria-valuenow='5']" \
                               "[aria-label='#{text("quorum_label", count: 5, needed: 20)}']")
      expect(page).to have_css(".dt-support-quorum--fill.-started[style*='width: 25%']")
      expect(page).to have_css(".dt-support-quorum--words strong", text: "5")
      expect(page).to have_css("form[data-remote='true'][action*='/ideas/#{idea.id}'][action*='/vote'] " \
                               "button.dt-support-button.js-support-button", text: I18n.t("ideas.support"))
      expect(page).not_to have_css(".dt-support-button--count")
      expect(page).not_to have_css(".dt-support-total")
      expect(page).not_to have_css(".button-support")
      expect(page).not_to have_css(".dt-support-share")
    end

    it "shows a support as given, offers to withdraw it and to share the idea" do
      idea.vote_by(voter: user, vote: "yes")
      idea.update_column(:cached_votes_up, 5)

      render_card

      expect(page).to have_css(".supports.-counter.-voted form[action*='/ideas/#{idea.id}'][action*='/unvote'] " \
                               "button.dt-support-button.-voted")
      expect(page).to have_css(".dt-support-button--label.-state", text: text("supported"))
      expect(page).to have_css(".dt-support-button--label.-undo[aria-hidden='true']", text: text("unsupport"))
      expect(page).to have_css(".dt-support-row .dt-support-share button[aria-expanded='false']")
      expect(page).to have_css(".dt-support-share--panel[hidden] .ssb-icon", visible: :all, minimum: 5)
    end

    it "says in words and with a check that the goal is reached" do
      idea.update_column(:cached_votes_up, 31)

      render_card

      expect(page).to have_css(".dt-support-quorum.-reached .dt-support-quorum--bar[aria-valuenow='20']" \
                               "[aria-label='#{text("quorum_reached_label", count: 31, needed: 20)}']")
      expect(page).to have_css(".dt-support-quorum--fill[style*='width: 100%']")
      expect(page).to have_css(".dt-support-quorum--reached", text: text("quorum_reached"))
      expect(page).to have_css(".dt-support-quorum--numbers", text: text("quorum_text", count: 31, needed: 20))
    end

    it "leads visitors who are not signed in to the sign-in" do
      allow(vc_test_controller).to receive(:current_user).and_return(nil)

      render_card

      expect(page).to have_css(".dt-support-row a.dt-support-button[href='/users/sign_in']",
                               text: I18n.t("ideas.support"))
      expect(page).to have_css(".dt-support-quorum--bar[aria-valuenow='5']")
      expect(page).not_to have_css("form")
    end
  end

  describe "on the detail page" do
    it "leaves the sharing to the side column and keeps the page in the answer" do
      idea.vote_by(voter: user, vote: "yes")
      idea.update_column(:cached_votes_up, 5)

      render_inline(Ideas::VotesComponent.new(idea, detail: true))

      expect(page).to have_css(".supports.-counter.-voted button.dt-support-button.-voted")
      expect(page).to have_css("input[type='hidden'][name='detail'][value='true']", visible: :all)
      expect(page).not_to have_css(".dt-support-share")
    end
  end
end
