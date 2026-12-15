require "rails_helper"

# Where a proposal waiting for an admin to accept it reaches other visitors, and
# the publish paths that decide whether it waits at all. The rules live in
# Proposals::HoldForModerationService and Ability; this file checks the wiring.
describe "Proposals waiting for admin acceptance", type: :request do
  # GDPR conformity turns both off on create, so they are opened afterwards.
  let(:author) do
    create(:user).tap { |user| user.update!(public_activity: true, public_interests: true) }
  end
  let(:projekt_phase) { create(:proposal_phase, active: true) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def require_admin_acceptance
    projekt_phase.settings
      .find_or_initialize_by(key: "feature.general.require_admin_acceptance")
      .update!(value: "active")
  end

  describe "publishing a proposal saved before the phase required acceptance" do
    let!(:saved_proposal) do
      create(:proposal, projekt_phase: projekt_phase, author: author, published_at: nil)
    end

    before do
      require_admin_acceptance
      login_as(author)
    end

    it "holds it back from the proposal page" do
      patch publish_proposal_path(saved_proposal)

      expect(saved_proposal.reload).to be_published
      expect(saved_proposal.admin_accepted).to be(false)
    end

    it "holds it back from the dashboard" do
      patch publish_proposal_dashboard_path(saved_proposal)

      expect(saved_proposal.reload).to be_published
      expect(saved_proposal.admin_accepted).to be(false)
    end
  end

  describe "for another visitor" do
    let!(:accepted_proposal) do
      create(:proposal, projekt_phase: projekt_phase, author: author, title: "Benches in the park")
    end
    let!(:pending_proposal) do
      create(
        :proposal,
        projekt_phase: projekt_phase,
        author: author,
        title: "Benches by the river",
        admin_accepted: false
      )
    end

    it "leaves it out of the suggestions on the new proposal form" do
      login_as(create(:user))

      get suggest_proposals_path(search: "benches"), xhr: true, params: { format: :js }

      expect(response.body).to include("Benches in the park")
      expect(response.body).not_to include("Benches by the river")
    end

    it "leaves the author's comments on it out of the author's public activity" do
      create(:comment, commentable: accepted_proposal, user: author)
      create(:comment, commentable: pending_proposal, user: author)

      get user_path(author, filter: "comments")

      expect(response.body).to include("Benches in the park")
      expect(response.body).not_to include("Benches by the river")
    end

    it "leaves it out of the proposals the author follows" do
      Follow.create!(followable: accepted_proposal, user: author)
      Follow.create!(followable: pending_proposal, user: author)

      get user_path(author, filter: "follows")

      expect(response.body).to include("Benches in the park")
      expect(response.body).not_to include("Benches by the river")
    end
  end
end
