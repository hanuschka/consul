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

  describe "the number of supports in the request" do
    def support_with(weight)
      post budget_investment_votes_path(budget, investment), params: { vote_weight: weight }, xhr: true

      expect(response).to have_http_status(:ok)
      investment.reload.total_votes
    end

    %w[1000 2 0 -5 1.9 many].each do |weight|
      it "refuses #{weight} where a support counts once" do
        expect(support_with(weight)).to eq 0
        expect(investment.votes_for).to be_empty
      end
    end

    it "refuses anything but a plain number" do
      expect(support_with(["1000"])).to eq 0
      expect(support_with({ a: "1000" })).to eq 0
    end

    it "counts once when the number is one or left empty" do
      expect(support_with("1")).to eq 1
      expect(support_with("")).to eq 1
    end

    it "does not raise a support that is already there" do
      investment.vote_by(voter: user, vote: "yes")

      expect(support_with("1000")).to eq 1
    end

    it "does not thank for a support it refused" do
      post budget_investment_votes_path(budget, investment), params: { vote_weight: 1000 }

      expect(response).to redirect_to(budget_investments_path(budget, heading_id: investment.heading.id))
      expect(flash[:notice]).to be_blank
    end

    it "thanks for a support it counted" do
      post budget_investment_votes_path(budget, investment)

      expect(flash[:notice]).to eq I18n.t("flash.actions.create.support")
    end

    context "where people hand out points" do
      before { budget.update!(voting_style: "distributed") }

      [1, 2, 3].each do |weight|
        it "counts #{weight}" do
          expect(support_with(weight)).to eq weight
        end
      end

      %w[1000 4 0 -5].each do |weight|
        it "refuses #{weight}" do
          expect(support_with(weight)).to eq 0
        end
      end
    end
  end
end
