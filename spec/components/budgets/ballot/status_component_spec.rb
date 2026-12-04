require "rails_helper"

describe Budgets::Ballot::StatusComponent, type: :component do
  let(:budget) { create(:budget_phase, active: true).reload.budget }
  let(:heading) { budget.heading }
  let(:ballot) { Budget::Ballot.create!(user: create(:user), budget: budget) }

  before do
    budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "balloting").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    heading.update!(price: 40_000, max_ballot_lines: 5)
  end

  def vote(price: 1_000, weight: 1)
    investment = create(:budget_investment, heading: heading, price: price, selected: true,
                                            feasibility: "feasible")
    Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: heading,
                             group: heading.group, budget: budget, line_weight: weight)
                        .save!(validate: false)
  end

  def words(key, **options)
    I18n.t("custom.budgets.ballot_status.#{key}", **options)
  end

  def render_status
    render_inline(described_class.new(ballot.reload, heading))
  end

  describe "where voters spend the money of the budget" do
    it "says what is left, what is spent and draws the share" do
      vote(price: 12_000)

      render_status

      expect(page).to have_css("#ballot_status.ballot-status .ballot-status--free",
                               text: words("free.money", amount: "28,000 Euro"), exact_text: true)
      expect(page).to have_css("#ballot_status_state",
                               text: words("spent.money", spent: "12,000", limit: "40,000 Euro"),
                               exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuemin='0'][aria-valuemax='100']" \
                               "[aria-valuenow='30'][aria-labelledby='ballot_status_state']")
      expect(page).to have_css(".ballot-status--fill[style='width: 30%']")
    end

    it "says so once nothing is left" do
      vote(price: 40_000)

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("complete.money"), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='100']")
    end

    it "never draws more than the whole" do
      vote(price: 12_000)
      heading.update!(price: 10_000)

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("complete.money"), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='100']")
      expect(page).to have_css(".ballot-status--fill[style='width: 100%']")
    end
  end

  describe "where voters have a number of votes" do
    before { budget.update_columns(voting_style: "approval") }

    it "counts the votes that are left and given" do
      heading.update!(max_ballot_lines: 2)
      vote

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("free.votes", count: 1), exact_text: true)
      expect(page).to have_css("#ballot_status_state", text: words("spent.votes", spent: 1, count: 2),
                                                       exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='50']")
      expect(page).to have_no_content("Euro")
    end

    it "says so once all votes are given" do
      heading.update!(max_ballot_lines: 1)
      vote

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("complete.votes"), exact_text: true)
    end

    it "draws nothing where no vote is to be given" do
      heading.update_columns(max_ballot_lines: 0)

      render_status

      expect(page).to have_css("[role='progressbar'][aria-valuenow='0']")
    end
  end

  describe "where voters hand out their votes" do
    before { budget.update_columns(voting_style: "distributed") }

    it "counts the votes of every line" do
      vote(weight: 3)

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("free.votes", count: 2), exact_text: true)
      expect(page).to have_css("#ballot_status_state", text: words("spent.votes", spent: 3, count: 5),
                                                       exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='60']")
    end
  end

  it "opens the own votes on a small screen and counts what is chosen" do
    vote(price: 12_000)
    vote(price: 8_000)

    render_status

    button = "button.ballot-status--mine.js-shared-modal-open[type='button'][data-shared-modal-id='ballot_sheet']"
    expect(page).to have_css(button, text: words("mine.title"))
    expect(page).to have_css("#{button} #ballot_status_count [aria-hidden='true']", text: "2", exact_text: true)
    expect(page).to have_css("#{button} #ballot_status_count .dt-sr", text: words("mine.chosen", count: 2))
  end
end
