require "rails_helper"

# What the page does not offer, the server refuses as well: requests sent past the button.
describe "Who may vote in a budget phase", type: :request do
  let(:user_status) { "registered" }
  let(:projekt_phase) { create(:budget_phase, active: true, user_status: user_status) }
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading }
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:investment) { create_investment }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    current_budget_phase("balloting")
    heading.update!(price: 40_000)
    login_as(user)
  end

  def current_budget_phase(current)
    kinds = Budget::Phase::PHASE_KINDS
    position = kinds.index(current)

    kinds.each_with_index do |kind, index|
      starts_at = (index - position).weeks.from_now - 3.days
      budget.phases.where(kind: kind).update_all(starts_at: starts_at, ends_at: starts_at + 1.week)
    end
  end

  def create_investment(price: 12_000)
    create(:budget_investment, heading: heading, price: price, selected: true, feasibility: "feasible")
  end

  def cast_vote(**params)
    post budget_ballot_lines_path(budget_id: budget.id, investment_id: investment.id,
                                  investments_ids: [investment.id], projekt_phase_id: projekt_phase.id,
                                  card: true, **params), xhr: true
  end

  def take_vote_back(**params)
    delete budget_ballot_line_path(id: investment.id, budget_id: budget.id,
                                   investments_ids: [investment.id], card: true, **params), xhr: true
  end

  def give_vote(voter, voted_for = investment, **attributes)
    ballot = Budget::Ballot.find_or_create_by!(user: voter, budget: budget)
    ballot.update!(attributes)
    ballot.add_investment(voted_for)
  end

  def votes_of(voter)
    Budget::Ballot::Line.joins(:ballot).where(budget_ballots: { user_id: voter.id, budget_id: budget.id })
  end

  def reason(key, **options)
    I18n.t("custom.projekt_phases.permission_problem.ballot_component.budget_phase.#{key}", **options)
  end

  def record_votes_on_site(officer)
    officing_manager = create(:officing_manager, user: officer)
    OfficingManagerAssignment.create!(officing_manager: officing_manager, projekt_phase: projekt_phase)
  end

  it "lets a person who may vote cast a vote and take it back" do
    cast_vote
    expect(response).to have_http_status(:ok)
    expect(votes_of(user).pluck(:investment_id)).to eq [investment.id]

    take_vote_back
    expect(response).to have_http_status(:ok)
    expect(votes_of(user)).to be_empty
  end

  it "lets a person take a vote back once the budget is used up" do
    give_vote(user)
    give_vote(user, create_investment(price: 28_000))

    take_vote_back

    expect(votes_of(user).pluck(:investment_id)).not_to include(investment.id)
  end

  describe "for another account" do
    # The answer is the one of every page without access: it leads away and draws no ballot.
    def expect_no_access
      expect(flash[:alert]).to be_present
      expect(response.body).to include("Turbolinks.visit(\"#{root_url}\"")
      expect(response.body).not_to include("ballot")
    end

    it "refuses to cast a vote" do
      cast_vote(offline_user_id: other_user.id)

      expect_no_access
      expect(votes_of(other_user)).to be_empty
      expect(votes_of(user)).to be_empty
    end

    it "refuses to take a vote back and says nothing about it" do
      give_vote(other_user)

      take_vote_back(offline_user_id: other_user.id)

      expect_no_access
      expect(votes_of(other_user).count).to eq 1
    end

    it "answers the same whether the account exists or not" do
      cast_vote(offline_user_id: 0)

      expect_no_access
      expect(votes_of(user)).to be_empty
    end

    it "refuses administrators who do not record votes on site" do
      create(:administrator, user: user)

      cast_vote(offline_user_id: other_user.id)

      expect_no_access
      expect(votes_of(other_user)).to be_empty
    end

    it "refuses staff who record votes for another phase" do
      officing_manager = create(:officing_manager, user: user)
      OfficingManagerAssignment.create!(officing_manager: officing_manager,
                                        projekt_phase: create(:budget_phase, active: true))

      cast_vote(offline_user_id: other_user.id)

      expect_no_access
      expect(votes_of(other_user)).to be_empty
    end
  end

  describe "for staff who record votes on site" do
    before { record_votes_on_site(user) }

    it "records and removes the vote of the person in front of them" do
      get officing_desk_officing_budget_path(budget, offline_user_id: other_user.id)
      expect(response).to have_http_status(:ok)

      cast_vote(offline_user_id: other_user.id)
      expect(votes_of(other_user).pluck(:investment_id)).to eq [investment.id]
      expect(votes_of(user)).to be_empty

      take_vote_back(offline_user_id: other_user.id)
      expect(votes_of(other_user)).to be_empty
    end

    it "still does so while the ballots are reviewed" do
      current_budget_phase("reviewing_ballots")

      cast_vote(offline_user_id: other_user.id)
      expect(votes_of(other_user).count).to eq 1

      take_vote_back(offline_user_id: other_user.id)
      expect(votes_of(other_user)).to be_empty
    end

    it "applies the restrictions of the phase to that person, not to staff" do
      projekt_phase.update!(age_restriction: create(:age_range, min_age: 18, max_age: 120))
      user.update!(date_of_birth: 15.years.ago)
      other_user.update!(date_of_birth: 30.years.ago)
      child = create(:user, date_of_birth: 15.years.ago)

      cast_vote(offline_user_id: other_user.id)
      cast_vote(offline_user_id: child.id)

      expect(votes_of(other_user).count).to eq 1
      expect(votes_of(child)).to be_empty
    end

    it "tells them why their own vote is refused" do
      user.update!(date_of_birth: 15.years.ago)
      projekt_phase.update!(age_restriction: create(:age_range, min_age: 18, max_age: 120))

      cast_vote

      expect(votes_of(user)).to be_empty
      expect(response.body).to include("participation-not-allowed")
    end
  end

  describe "against the restrictions of the phase" do
    def expect_refusal
      expect { cast_vote }.not_to change { votes_of(user).count }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("participation-not-allowed")

      give_vote(user)
      expect { take_vote_back }.not_to change { votes_of(user).count }
    end

    it "refuses a person who is too young" do
      projekt_phase.update!(age_restriction: create(:age_range, min_age: 18, max_age: 120))
      user.update!(date_of_birth: 15.years.ago)

      expect_refusal
    end

    it "refuses a person who lives elsewhere" do
      projekt_phase.update!(geozone_restricted: "only_citizens")
      user.update!(plz: "99999")

      expect_refusal
    end

    it "refuses an organisation and says so" do
      Organization.new(user: user, name: "Club", responsible_name: "Jo").save!(validate: false)

      expect_refusal
      expect(response.body).to include(I18n.t("votes.organizations"))
    end

    it "refuses a person who already voted on site" do
      allow_any_instance_of(Budget::Ballot).to receive(:casted_offline?).and_return(true)

      expect_refusal
      expect(response.body).to include(reason(:casted_offline))
    end

    it "refuses everybody once the phase is over" do
      projekt_phase.update!(end_date: 1.day.ago)
      allow_any_instance_of(ProjektPhase::BudgetPhase).to receive(:expired?).and_return(true)

      expect_refusal
      expect(response.body).to include(reason(:phase_expired))
    end

    context "where only verified people may vote" do
      let(:user_status) { "verified" }

      it "refuses a person who is not verified" do
        expect_refusal
      end

      it "keeps the provisional vote of a person who is not verified" do
        Budget::Ballot.create!(user: user, budget: budget, conditional: true)

        cast_vote
        expect(votes_of(user).count).to eq 1
        expect(response.body).not_to include("participation-not-allowed")

        take_vote_back
        expect(votes_of(user)).to be_empty
      end

      it "refuses a verified person the phase excludes, even with a provisional ballot" do
        user.update!(verified_at: Time.current, date_of_birth: 15.years.ago)
        projekt_phase.update!(age_restriction: create(:age_range, min_age: 18, max_age: 120))
        Budget::Ballot.create!(user: user, budget: budget, conditional: true)

        expect_refusal
      end
    end
  end

  describe "with more votes than the page offers" do
    it "counts one vote per project where voters spend money" do
      cast_vote(line_weight: 1_000)

      expect(investment.total_ballot_votes).to be <= 1
    end

    context "where voters hand out points" do
      before do
        budget.update!(voting_style: "distributed")
        heading.update!(max_ballot_lines: 5)
      end

      it "accepts the points a voter has" do
        cast_vote(line_weight: 5)

        expect(votes_of(user).sum(:line_weight)).to eq 5
      end

      it "refuses more points than a voter has left" do
        Budget::Ballot.create!(user: user, budget: budget).add_investment(create_investment, 3)

        cast_vote(line_weight: 3)

        expect(votes_of(user).sum(:line_weight)).to eq 3
      end

      it "refuses negative points, which would free up more" do
        cast_vote(line_weight: -100)

        expect(votes_of(user)).to be_empty
      end
    end
  end
end
