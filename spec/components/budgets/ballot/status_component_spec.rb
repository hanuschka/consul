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

  def proposal(price: 1_000)
    create(:budget_investment, heading: heading, price: price, selected: true, feasibility: "feasible")
  end

  def vote(price: 1_000, weight: 1)
    investment = proposal(price: price)
    Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: heading,
                             group: heading.group, budget: budget, line_weight: weight)
                        .save!(validate: false)
    investment
  end

  def words(key, **options)
    I18n.t("custom.budgets.ballot_status.#{key}", **options)
  end

  def render_status
    render_inline(described_class.new(ballot.reload, heading))
  end

  describe "where voters spend the money of the budget" do
    it "says large what is left and beside it what is spent" do
      vote(price: 12_000)
      proposal(price: 5_000)

      render_status

      expect(page).to have_css("#ballot_status.ballot-status #ballot_status_figures .ballot-status--free",
                               text: words("free.money", amount: "28,000 Euro"), exact_text: true)
      expect(page).to have_css(".ballot-status--free .ballot-status--amount", text: "28,000", exact_text: true)
      expect(page).to have_css(".ballot-status--free .ballot-status--unit", text: "Euro left", exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text",
                               text: words("spent.money", spent: "12,000", limit: "40,000 Euro"),
                               exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--note[aria-hidden='true']", visible: :all)
    end

    it "draws every choice as a piece as wide as its price and the rest as the room that is left" do
      first = vote(price: 12_000)
      second = vote(price: 8_000)

      render_status

      track = "[role='progressbar'][aria-valuemin='0'][aria-valuemax='100'][aria-valuenow='50']"
      expect(page).to have_css("#{track}[aria-label='#{words("label")}']")
      expect(page).to have_css("#{track}[aria-valuetext='20,000 of 40,000 Euro allocated, 20,000 Euro left']")
      expect(page).to have_css("#{track} .ballot-status--piece", count: 3)
      expect(page).to have_css("#{track} .ballot-status--piece[aria-hidden='true']", count: 3)
      expect(page).to have_css(".ballot-status--piece:nth-child(1)[data-id='#{first.id}'][style='flex-grow: 12000']")
      expect(page).to have_css(".ballot-status--piece:nth-child(2)[data-id='#{second.id}'][style='flex-grow: 8000']")
      expect(page).to have_css(".ballot-status--piece.-empty:nth-child(3)[style='flex-grow: 20000']")
      expect(page).to have_no_css(".ballot-status--piece.-slot")
    end

    it "invites to choose while nothing is spent" do
      proposal(price: 5_000)

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("free.money", amount: "40,000 Euro"),
                                                       exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text", text: words("start"), exact_text: true)
      expect(page).to have_css(".ballot-status--piece", count: 1)
      expect(page).to have_css(".ballot-status--piece.-empty")
      expect(page).to have_css("#ballot_status_figures[data-left='40000'][data-spent='0'][data-done='false']")
    end

    it "says so once nothing is left, and that the choice is saved" do
      vote(price: 40_000)

      render_status

      expect(page).to have_css(".ballot-status--free .ballot-status--done", text: words("complete.short"),
                                                                           exact_text: true)
      expect(page).to have_css(".ballot-status--done svg[aria-hidden='true']")
      expect(page).to have_no_css(".ballot-status--amount")
      expect(page).to have_css("#ballot_status_state .ballot-status--text", text: words("saved"), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='100']" \
                               "[aria-valuetext='#{words("complete.money")}']")
      expect(page).to have_no_css(".ballot-status--piece.-empty")
      expect(page).to have_css("#ballot_status_figures[data-left='0'][data-done='true']" \
                               "[data-live='#{words("complete.money")}. #{words("saved")}']")
    end

    it "says so once no other proposal fits into what is left" do
      vote(price: 12_000)
      proposal(price: 30_000)

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("free.money", amount: "28,000 Euro"),
                                                       exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text", text: words("full"), exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text i.fa-check[aria-hidden='true']")
      expect(page).to have_css("#ballot_status_figures[data-done='true']" \
                               "[data-live='#{words("free.money", amount: "28,000 Euro")}. " \
                               "#{words("live.full")} #{words("saved")}']")
    end

    it "keeps counting while another proposal still fits" do
      vote(price: 12_000)
      proposal(price: 30_000)
      proposal(price: 28_000)

      render_status

      expect(page).to have_css("#ballot_status_state .ballot-status--text",
                               text: words("spent.money", spent: "12,000", limit: "40,000 Euro"),
                               exact_text: true)
      expect(page).to have_css("#ballot_status_figures[data-done='false']" \
                               "[data-live='#{words("free.money", amount: "28,000 Euro")}.']")
    end

    it "never draws more than the whole" do
      vote(price: 12_000)
      heading.update!(price: 10_000)

      render_status

      expect(page).to have_css(".ballot-status--done", text: words("complete.short"), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='100']")
      expect(page).to have_css(".ballot-status--piece", count: 1)
      expect(page).to have_css("#ballot_status_figures[data-left='0']")
    end

    it "hands the script what it needs to count and to preview" do
      vote(price: 12_000)

      render_status

      expect(page).to have_css("#ballot_status[data-style='money'][data-delimiter=',']" \
                               "[data-preview='#{words("preview.money", amount: "%{n} Euro")}']" \
                               "[data-preview-complete='#{words("preview.complete")}']")
      expect(page).to have_css("#ballot_status_figures[data-left='28000'][data-spent='12000'][data-limit='40000']")
    end
  end

  describe "where voters have a number of votes" do
    before { budget.update_columns(voting_style: "approval") }

    it "counts the votes that are left and given, a place for each" do
      heading.update!(max_ballot_lines: 3)
      chosen = vote

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("free.votes", count: 2), exact_text: true)
      expect(page).to have_css(".ballot-status--amount", text: "2", exact_text: true)
      expect(page).to have_css(".ballot-status--unit", text: "votes left", exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text",
                               text: words("spent.votes", spent: 1, count: 3), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='33']")
      expect(page).to have_css(".ballot-status--piece.-slot", count: 3)
      expect(page).to have_css(".ballot-status--piece.-slot[data-id='#{chosen.id}']:not(.-empty)", count: 1)
      expect(page).to have_css(".ballot-status--piece.-slot.-empty", count: 2)
      expect(page).to have_no_content("Euro")
    end

    it "says so once all votes are given" do
      heading.update!(max_ballot_lines: 1)
      vote
      proposal

      render_status

      expect(page).to have_css(".ballot-status--done", text: words("complete.short"), exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text", text: words("saved"), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuetext='#{words("complete.votes")}']")
    end

    it "never takes a rest of votes for a rest in which nothing fits" do
      heading.update!(max_ballot_lines: 3)
      vote

      render_status

      expect(page).to have_css("#ballot_status_figures[data-done='false']")
    end

    it "draws nothing where no vote is to be given" do
      heading.update_columns(max_ballot_lines: 0)

      render_status

      expect(page).to have_css("[role='progressbar'][aria-valuenow='0']")
      expect(page).to have_no_css(".ballot-status--piece")
    end

    it "draws one line once the places would get too narrow" do
      heading.update!(max_ballot_lines: 30)
      chosen = vote

      render_status

      expect(page).to have_no_css(".ballot-status--piece.-slot")
      expect(page).to have_css(".ballot-status--piece[data-id='#{chosen.id}'][style='flex-grow: 1']")
      expect(page).to have_css(".ballot-status--piece.-empty[style='flex-grow: 29']")
    end

    it "hands the script the words of votes" do
      render_status

      expect(page).to have_css("#ballot_status[data-style='votes']" \
                               "[data-preview-one='#{words("preview.votes", count: 1)}']" \
                               "[data-preview-other='#{words("preview.votes", count: "%{n}")}']")
    end
  end

  describe "where voters hand out their votes" do
    before { budget.update_columns(voting_style: "distributed") }

    it "gives every vote of a line its place" do
      chosen = vote(weight: 3)

      render_status

      expect(page).to have_css(".ballot-status--free", text: words("free.votes", count: 2), exact_text: true)
      expect(page).to have_css("#ballot_status_state .ballot-status--text",
                               text: words("spent.votes", spent: 3, count: 5), exact_text: true)
      expect(page).to have_css("[role='progressbar'][aria-valuenow='60']")
      expect(page).to have_css(".ballot-status--piece.-slot[data-id='#{chosen.id}']", count: 3)
      expect(page).to have_css(".ballot-status--piece.-slot.-empty", count: 2)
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
