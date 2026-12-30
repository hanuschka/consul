require "rails_helper"

describe Budgets::Ballot::MineComponent, type: :component do
  let(:budget) { create(:budget_phase, active: true).reload.budget }
  let(:heading) { budget.heading }
  let(:ballot) { Budget::Ballot.create!(user: create(:user), budget: budget) }
  let(:last_day) { 1.week.from_now.to_date }

  before do
    budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "balloting")
          .update_all(starts_at: 1.week.ago, ends_at: last_day.end_of_day + 1.second)
    heading.update!(price: 40_000, max_ballot_lines: 5)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by).and_return(nil)
  end

  def vote(title:, price: 1_000, weight: 1)
    investment = create(:budget_investment, heading: heading, title: title, price: price, selected: true,
                                            feasibility: "feasible")
    Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: heading,
                             group: heading.group, budget: budget, line_weight: weight)
                        .save!(validate: false)
    investment
  end

  def words(key, **options)
    I18n.t("custom.budgets.ballot_status.mine.#{key}", **options)
  end

  def render_mine
    render_inline(described_class.new(ballot.reload, heading, investment_ids: [7, 8]))
  end

  it "says that nothing is chosen yet and until when the choice can change" do
    render_mine

    expect(page).to have_css(".ballot-mine .ballot-mine--empty", text: words("empty"), exact_text: true)
    expect(page).to have_no_css(".ballot-mine--list")
    expect(page).to have_css(".ballot-mine--hint",
                             text: words("hint", date: I18n.l(last_day, format: :long)), exact_text: true)
  end

  it "says the time as well where the vote ends during the day" do
    ends_at = last_day.in_time_zone.change(hour: 14)
    budget.phases.where(kind: "balloting").update_all(ends_at: ends_at)

    render_mine

    expect(page).to have_css(".ballot-mine--hint", text: "14:00")
  end

  it "lists what is chosen with its price and a way to take it back" do
    investment = vote(title: "Fruit trees", price: 12_000)

    render_mine

    expect(page).to have_css(".ballot-mine--count", text: words("chosen", count: 1), exact_text: true)
    expect(page).to have_no_css(".ballot-mine--empty")

    within_row = ".ballot-mine--list li.ballot-mine--row"
    expect(page).to have_css(within_row, count: 1)
    expect(page).to have_link("Fruit trees", href: Rails.application.routes.url_helpers
                                                      .budget_investment_path(budget, investment))
    expect(page).to have_css("#{within_row} .ballot-mine--worth", text: "12,000 Euro", exact_text: true)

    form = "#{within_row} form[action^='/budgets/#{budget.id}/ballot/lines/#{investment.id}']" \
           "[action*='card=true'][action*='mine=true'][action*='investments_ids'][data-remote='true']"
    expect(page).to have_css("#{form} input[name='_method'][value='delete']", visible: :all)
    expect(page).to have_css("#{form} button.ballot-mine--remove" \
                             "[aria-label='#{words("remove", title: "Fruit trees")}']")
  end

  it "reads like a receipt: the price beside the title, the sum below the choices" do
    vote(title: "Fruit trees", price: 12_000)
    vote(title: "Fitness trail", price: 8_000)

    render_mine

    expect(page).to have_css(".ballot-mine--row > .ballot-mine--title + .ballot-mine--worth", count: 2)
    expect(page).to have_css(".ballot-mine--list + .ballot-mine--sum", count: 1)
    expect(page).to have_css(".ballot-mine--sum .ballot-mine--sum-label", text: words("sum"), exact_text: true)
    expect(page).to have_css(".ballot-mine--sum .ballot-mine--sum-value", text: "20,000 Euro", exact_text: true)
  end

  it "sums up the votes against the votes there are where voters have a number of votes" do
    budget.update_columns(voting_style: "distributed")
    vote(title: "Fruit trees", weight: 3)

    render_mine

    expect(page).to have_css(".ballot-mine--sum-value", text: words("sum_votes", spent: 3, count: 5),
                                                        exact_text: true)
  end

  it "has no sum while nothing is chosen" do
    render_mine

    expect(page).to have_no_css(".ballot-mine--sum")
  end

  it "takes a vote back with a quiet drawn cross and marks the last day with a calendar" do
    vote(title: "Fruit trees")

    render_mine

    expect(page).to have_css(".ballot-mine--remove svg[aria-hidden='true']")
    expect(page).to have_no_css(".ballot-mine--remove .fa-times")
    expect(page).to have_css(".ballot-mine--hint > i.far.fa-calendar[aria-hidden='true']")
  end

  it "counts one vote for every choice where voters have a number of votes" do
    budget.update_columns(voting_style: "approval")
    vote(title: "Fruit trees", price: 12_000)
    vote(title: "New paths", price: 30_000)

    render_mine

    expect(page).to have_css(".ballot-mine--count", text: words("chosen", count: 2), exact_text: true)
    expect(page).to have_css(".ballot-mine--worth", text: words("weight", count: 1), exact_text: true, count: 2)
    expect(page).to have_no_content("Euro")
  end

  it "counts the votes of a line where voters hand out their votes" do
    budget.update_columns(voting_style: "distributed")
    vote(title: "Fruit trees", weight: 3)

    render_mine

    expect(page).to have_css(".ballot-mine--worth", text: words("weight", count: 3), exact_text: true)
  end

  it "offers no way back to whoever may no longer vote" do
    vote(title: "Fruit trees")
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
      .and_return(:not_verified)

    render_mine

    expect(page).to have_css(".ballot-mine--row", text: "Fruit trees")
    expect(page).to have_no_css(".ballot-mine--remove")
  end

  it "still takes a vote back once money or votes have run out" do
    vote(title: "Fruit trees")
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
      .and_return(:not_enough_money)

    render_mine

    expect(page).to have_css(".ballot-mine--remove")
  end

  it "leaves the choices of another heading out" do
    other = create(:budget_heading, group: heading.group, price: 5_000)
    investment = create(:budget_investment, heading: other, title: "Elsewhere", selected: true)
    Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: other, group: other.group,
                             budget: budget).save!(validate: false)

    render_mine

    expect(page).to have_no_content("Elsewhere")
    expect(page).to have_css(".ballot-mine--empty")
  end

  it "carries no ids, so the page can show it twice" do
    vote(title: "Fruit trees")

    render_mine

    expect(page).to have_no_css("[id]")
  end
end
