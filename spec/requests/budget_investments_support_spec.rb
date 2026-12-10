require "rails_helper"

describe "Supporting a budget investment" do
  let(:investment) { create(:budget_investment, feasibility: "feasible") }
  let(:budget) { investment.budget }
  let(:user) { create(:user) }

  before do
    Setting["process.budgets"] = true
    # The phase of the project ends with the last stage of the budget.
    budget.phases.update_all(enabled: true, starts_at: 2.months.from_now, ends_at: 3.months.from_now)
    budget.phases.where(kind: %w[informing accepting reviewing])
          .update_all(starts_at: 2.months.ago, ends_at: 1.month.ago)
    budget.phases.find_by(kind: "selecting").update_columns(starts_at: 1.day.ago, ends_at: 1.month.from_now)
    budget.update_columns(phase: "selecting")
    login_as(user)
  end

  it "answers the card of a list in the look of the cards" do
    post budget_investment_votes_path(budget, investment), params: { card: "true" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("budget_investment_#{investment.id}_votes")
    expect(response.body).to include("supports -counter -voted")
    expect(investment.reload.total_votes).to eq 1
  end

  it "answers the page of an investment in its own look" do
    post budget_investment_votes_path(budget, investment), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("button-remove-support")
    expect(response.body).not_to include("-counter")
  end

  it "takes a support back and keeps the look of the card" do
    investment.vote_by(voter: user, vote: "yes")
    vote = investment.votes_for.find_by!(voter: user)

    delete budget_investment_vote_path(budget, investment, vote), params: { card: "true" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("supports -counter")
    expect(response.body).not_to include("-voted")
    expect(investment.reload.total_votes).to eq 0
  end
end
