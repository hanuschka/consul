require "rails_helper"

describe Budgets::Results::ListComponent, type: :component do
  let(:budget) { create(:budget_phase, active: true).reload.budget }
  let(:heading) { budget.heading }
  let(:ballots) { Array.new(6) { Budget::Ballot.create!(user: create(:user), budget: budget) } }

  before { heading.update!(price: 40_000) }

  def proposal(title, votes:, price: 1_000, winner: false, incompatible: false)
    investment = create(:budget_investment, heading: heading, title: title, price: price, selected: true,
                                            feasibility: "feasible", winner: winner, incompatible: incompatible)
    ballots.first(votes).each do |ballot|
      Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: heading,
                               group: heading.group, budget: budget, line_weight: 1)
                          .save!(validate: false)
    end
    investment
  end

  def words(key, **options)
    I18n.t("custom.budgets.results.#{key}", **options)
  end

  def render_results
    render_inline(described_class.new(budget.reload, heading.reload, Budget::Result.new(budget, heading).investments))
  end

  # The example of the decision: 40,000 Euro, the most voted first, each one wins while it fits.
  def example
    proposal("Sun sail", votes: 6, price: 9_000, winner: true)
    proposal("New paths", votes: 5, price: 30_000, winner: true)
    proposal("Table tennis", votes: 4, price: 6_000)
    proposal("Drinking fountain", votes: 3, price: 900, winner: true)
    proposal("Fruit trees", votes: 2, price: 8_000)
  end

  it "says in one line what is spent of the budget and how many won" do
    example

    render_results

    expect(page).to have_css(".budget-results--summary .budget-results--spent",
                             text: words("spent", spent: "39,900", total: "40,000 Euro"), exact_text: true)
    expect(page).to have_css(".budget-results--summary .budget-results--won",
                             text: words("won", count: 3), exact_text: true)
    expect(page).to have_css(".budget-results--summary .budget-results--bar[aria-hidden='true'] " \
                             ".budget-results--fill[style*='width: 99.75%']")
  end

  it "ranks the winners in one card with their votes and their price" do
    example

    render_results

    expect(page).to have_css("h3.budget-results--title", text: words("winners"), exact_text: true)
    rows = page.all("ol.budget-results--ranking > li.budget-results--row")
    expect(rows.map { |row| row.find(".budget-results--name").text }).to eq ["Sun sail", "New paths", "Drinking fountain"]
    expect(rows.map { |row| row.find(".budget-results--votes").text }).to eq [
      words("votes", count: 6), words("votes", count: 5), words("votes", count: 3)
    ]
    expect(rows.map { |row| row.find(".budget-results--price").text }).to eq ["9,000 Euro", "30,000 Euro", "900 Euro"]
    expect(page).to have_css("li.budget-results--row:first-child .budget-results--fill[style*='width: 100.0%']")
    expect(page).to have_css("li.budget-results--row:last-child .budget-results--fill[style*='width: 50.0%']")
    expect(page).to have_link("Sun sail", href: Rails.application.routes.url_helpers
                                                  .budget_investment_path(budget, Budget::Investment.find_by(title: "Sun sail")))
  end

  it "folds the others away and says for each why it did not win" do
    example
    proposal("Benches", votes: 1, price: 3_500, incompatible: true)

    render_results

    expect(page).to have_css("details.budget-results--rest:not([open]) > summary",
                             text: words("rest", count: 3), exact_text: true)
    rows = page.all("details.budget-results--rest li.budget-results--other", visible: :all)
    expect(rows.map { |row| row.find(".budget-results--name", visible: :all).text(:all) })
      .to eq ["Table tennis", "Fruit trees", "Benches"]
    expect(rows.map { |row| row.find(".budget-results--reason", visible: :all).text(:all) }).to eq [
      words("reason.money", rest: "1,000 Euro"),
      words("reason.money", rest: "100 Euro"),
      words("reason.incompatible")
    ]
    expect(rows.first.find(".budget-results--figures", visible: :all).text(:all))
      .to eq "#{words("votes", count: 4)} · 6,000 Euro"
  end

  it "names too few votes where the money is no reason" do
    budget.update!(max_number_of_winners: 1)
    proposal("Sun sail", votes: 3, price: 9_000, winner: true)
    proposal("Benches", votes: 2, price: 100)

    render_results

    expect(page).to have_css(".budget-results--reason", text: words("reason.votes"), exact_text: true, visible: :all)
  end

  it "counts the votes instead of the money where the budget shows no money" do
    budget.update!(hide_money: true)
    proposal("Sun sail", votes: 3, price: nil, winner: true)
    proposal("Benches", votes: 2, price: nil)

    render_results

    expect(page).to have_css(".budget-results--summary .budget-results--won", text: words("won", count: 1), exact_text: true)
    expect(page).to have_css(".budget-results--summary .budget-results--cast", text: words("cast", count: 5), exact_text: true)
    expect(page).to have_no_css(".budget-results--spent")
    expect(page).to have_no_css(".budget-results--price")
    expect(page).to have_css(".budget-results--reason", text: words("reason.votes"), exact_text: true, visible: :all)
    expect(page.find(".budget-results--figures", visible: :all).text(:all)).to eq words("votes", count: 2)
  end

  it "shows shares instead of numbers where the budget shows percentages only" do
    allow(budget).to receive(:show_percentage_values_only?).and_return(true)
    budget.update!(hide_money: true)
    proposal("Sun sail", votes: 3, price: nil, winner: true)
    proposal("Benches", votes: 1, price: nil)

    render_inline(described_class.new(budget, heading.reload, Budget::Result.new(budget, heading).investments))

    expect(page).to have_css(".budget-results--votes", text: words("share", share: "75"), exact_text: true)
    expect(page).to have_no_css(".budget-results--cast")
  end

  it "says that the winners are not known yet when none is marked" do
    proposal("Sun sail", votes: 3, price: 9_000)

    render_results

    expect(page).to have_css(".budget-results--none", text: words("none"), exact_text: true)
    expect(page).to have_no_css("ol.budget-results--ranking")
    expect(page).to have_no_css(".budget-results--reason", visible: :all)
  end
end
