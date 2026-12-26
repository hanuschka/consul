require "rails_helper"

describe "Adm officing budget desk", type: :request do
  let(:budget) { create(:budget, :with_heading) }
  let(:officer) { create(:administrator).user }
  let(:offline_user) { create(:user) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    allow_any_instance_of(ProjektPhase::BudgetPhase).to receive(:permission_problem).and_return(nil)

    officing_manager = OfficingManager.create!(user: officer)
    OfficingManagerAssignment.create!(officing_manager: officing_manager, projekt_phase: budget.projekt_phase)

    login_as(officer)
  end

  def current_budget_phase(kind)
    budget.phases.where.not(kind: kind).update_all(enabled: false)
    budget.phases.where(kind: kind).update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)
  end

  def create_investments(count, **attributes)
    create_list(:budget_investment, count, heading: budget.heading, feasibility: "feasible", **attributes)
  end

  def open_desk
    get officing_desk_adm_officing_budget_path(budget, offline_user_id: offline_user.id)
  end

  def listed_ids
    response.body.scan(/Investment \d+ #(\d+)/).flatten.map(&:to_i)
  end

  describe "while balloting" do
    before { current_budget_phase("balloting") }

    it "lists every selected investment on one page" do
      investments = create_investments(34, selected: true)

      open_desk

      expect(response).to have_http_status(:ok)
      expect(listed_ids).to match_array investments.map(&:id)
      expect(response.body).not_to include("pagy")
    end

    it "lists the investments by their number" do
      investments = create_investments(5, selected: true)
      investments.first.update_column(:price, 1)

      open_desk

      expect(listed_ids).to eq investments.map(&:id).sort
    end

    it "records the points of the voter and takes them back, but never more than are left" do
      budget.update!(voting_style: "distributed")
      budget.heading.update!(max_ballot_lines: 5)
      first, second = create_investments(2, selected: true)
      open_desk
      ballot = Budget::Ballot.find_by!(user: offline_user, budget: budget)

      post adm_officing_budget_ballot_lines_path(budget, investment_id: first.id, line_weight: 3,
                                                         offline_user_id: offline_user.id)
      post adm_officing_budget_ballot_lines_path(budget, investment_id: second.id, line_weight: 3,
                                                         offline_user_id: offline_user.id)
      expect(ballot.lines.pluck(:investment_id, :line_weight)).to eq [[first.id, 3]]

      delete adm_officing_budget_ballot_line_path(budget, ballot.lines.first, offline_user_id: offline_user.id)
      expect(ballot.lines.reload).to be_empty
    end
  end

  describe "while selecting" do
    before { current_budget_phase("selecting") }

    it "marks the investment the voter already supports" do
      supported, *others = create_investments(3)
      supported.vote_by(voter: offline_user, vote: "yes")

      open_desk

      expect(response.body.scan(I18n.t("adm.officing.budgets.investment_vote.revoke")).size).to eq 1
      expect(response.body.scan(I18n.t("adm.officing.budgets.investment_vote.support")).size).to eq others.size
    end

    it "shows the weight of a distributed vote" do
      budget.update!(voting_style: "distributed")
      supported = create_investments(1).first
      supported.vote_by(voter: offline_user, vote: "yes", vote_weight: 3)

      open_desk

      expect(response.body).to include(I18n.t("adm.officing.budgets.investment_vote.weight", count: 3))
    end

    def record_support(investment, weight)
      voter = { offline_user_id: offline_user.id }
      post adm_officing_budget_investment_votes_path(budget, investment_id: investment.id, **voter),
           params: { vote_weight: weight }

      expect(response).to redirect_to(officing_desk_adm_officing_budget_path(budget, voter))
      investment.reload.total_votes
    end

    it "records a support that counts once and takes it back" do
      investment = create_investments(1).first

      expect(record_support(investment, nil)).to eq 1

      delete adm_officing_budget_investment_vote_path(budget, investment, offline_user_id: offline_user.id)
      expect(investment.reload.total_votes).to eq 0
    end

    it "refuses any other number where a support counts once" do
      investment = create_investments(1).first

      [1000, 2, 0, -5].each { |weight| expect(record_support(investment, weight)).to eq 0 }
    end

    it "records one to three points where people hand out points, nothing else" do
      budget.update!(voting_style: "distributed")
      investments = create_investments(3)

      [1000, 4, 0, -5].each { |weight| expect(record_support(investments.first, weight)).to eq 0 }
      investments.each.with_index(1) do |investment, weight|
        expect(record_support(investment, weight)).to eq weight
      end
    end
  end
end
