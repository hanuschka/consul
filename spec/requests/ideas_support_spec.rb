require "rails_helper"

describe "Supporting an idea" do
  let(:idea) { create(:idea, :accepted) }
  let(:user) { create(:user) }

  before do
    Setting["process.ideas"] = true
    login_as(user)
  end

  it "answers the card of a list in the look of the cards" do
    post vote_idea_path(idea, value: "yes"), params: { card: "true" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("support_idea_#{idea.id}")
    expect(response.body).to include("supports -counter -voted")
    expect(idea.reload.cached_votes_up).to eq 1
  end

  it "answers the page of an idea in its own look" do
    post vote_idea_path(idea, value: "yes"), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("supports idea")
    expect(response.body).not_to include("-counter")
  end

  it "takes a support back and keeps the look of the card" do
    idea.vote_by(voter: user, vote: "yes")

    post unvote_idea_path(idea), params: { card: "true" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("supports -counter")
    expect(response.body).not_to include("-voted")
    expect(idea.reload.cached_votes_up).to eq 0
  end
end
