require "rails_helper"

describe "Voting in a budget phase on the projekt page", type: :request do
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading }
  let(:page) { projekt_phase.projekt.page }
  let(:user) { create(:user, :verified) }
  let(:html) { Capybara.string(response.body) }
  let!(:investment) do
    create(:budget_investment, heading: heading, title: "Fruit trees", price: 12_000, selected: true,
                               feasibility: "feasible")
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by).and_return(nil)
    budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "balloting").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    heading.update!(price: 40_000)
  end

  def words(key, **options)
    I18n.t("custom.budgets.ballot_status.#{key}", **options)
  end

  context "signed in" do
    before { login_as(user) }

    it "shows the status of the ballot, the own votes in the side column and in a sheet" do
      get page_path(page.slug, projekt_phase_id: projekt_phase.id)

      expect(response).to have_http_status(:ok)
      expect(html).to have_css("#footer-content #ballot_status.ballot-status", count: 1)
      expect(html).to have_css("#ballot_status .ballot-status--free",
                               text: words("free.money", amount: "40,000 Euro"))
      expect(html).to have_css("#ballot_status_live[aria-live='polite']", visible: :all)
      expect(html).to have_css("#sidebar .sidebar-card.ballot-mine-card .ballot-mine .ballot-mine--empty")
      expect(html).to have_css("dialog#ballot_sheet.shared-modal.ballot-sheet #ballot_sheet_list .ballot-mine",
                               visible: :all)
    end

    it "no longer shows the old bar and the old list of votes" do
      get page_path(page.slug, projekt_phase_id: projekt_phase.id)

      expect(html).to have_no_css(".sticky-ballot-progress-bar")
      expect(html).to have_no_css("#progress_bar")
      expect(html).to have_no_css(".my-ballot")
      expect(html).to have_no_css(".jumbo-budget")
    end

    it "redraws status, side column and sheet after a vote" do
      post budget_ballot_lines_path(budget_id: budget.id, investment_id: investment.id,
                                    investments_ids: [investment.id], projekt_phase_id: projekt_phase.id,
                                    card: true), xhr: true

      expect(response).to have_http_status(:ok)
      expect(Budget::Ballot.find_by(user: user, budget: budget).investments).to eq [investment]
      expect(response.body).to include("ballot_status_figures")
      expect(response.body).to include("ballot_sheet_list")
      expect(response.body).to include(words("free.money", amount: "28,000 Euro"))
      expect(response.body).to include("ballot-mine--row")
      expect(response.body).to include("App.BallotStatus.refresh")
      expect(response.body).to include(words("note.given", title: "Fruit trees"))
      expect(response.body).to include(words("note.given_short"))
      expect(response.body).to include(words("live.given", title: "Fruit trees"))
      expect(response.body).not_to include(words("note.taken_short"))
    end

    it "redraws them as well after a vote is taken back" do
      ballot = Budget::Ballot.create!(user: user, budget: budget)
      ballot.add_investment(investment)

      delete budget_ballot_line_path(id: investment.id, budget_id: budget.id,
                                     investments_ids: [investment.id], card: true), xhr: true

      expect(response).to have_http_status(:ok)
      expect(ballot.reload.investments).to be_empty
      expect(response.body).to include("ballot_status_figures")
      expect(response.body).to include(words("free.money", amount: "40,000 Euro"))
      expect(response.body).to include("ballot-mine--empty")
      expect(response.body).not_to include(".ballot-mine-card .ballot-mine--count")
      expect(response.body).to include(words("note.taken", title: "Fruit trees"))
      expect(response.body).to include(words("note.taken_short"))
      expect(response.body).to include(words("live.taken", title: "Fruit trees"))
    end

    it "keeps the focus in the card of the own votes when a vote is taken back there" do
      ballot = Budget::Ballot.create!(user: user, budget: budget)
      ballot.add_investment(investment)

      delete budget_ballot_line_path(id: investment.id, budget_id: budget.id,
                                     investments_ids: [investment.id], card: true, mine: true), xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(".ballot-mine-card .ballot-mine--count, .ballot-mine-card .ballot-mine--empty")
    end
  end

  it "shows visitors neither status nor own votes" do
    get page_path(page.slug, projekt_phase_id: projekt_phase.id)

    expect(response).to have_http_status(:ok)
    expect(html).to have_no_css("#ballot_status")
    expect(html).to have_no_css("dialog#ballot_sheet", visible: :all)
    expect(html).to have_no_css(".ballot-mine-card")
  end
end
