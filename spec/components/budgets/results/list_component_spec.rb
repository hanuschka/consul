require "rails_helper"

describe Budgets::Results::ListComponent, type: :component, controller: ApplicationController do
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
  end

  it "shows what is spent as one piece per winner, as wide as its price, and what is left" do
    example

    render_results

    pieces = page.all(".budget-results--summary .budget-results--bar.-pieces[aria-hidden='true'] > .budget-results--piece")
    expect(pieces.map { |piece| piece["data-piece"] }).to eq %w[0 1 2]
    expect(pieces.map { |piece| piece["style"][/flex-grow: (\d+)/, 1] }).to eq %w[9000 30000 900]
    expect(pieces.map { |piece| piece["title"] }).to eq [
      "Sun sail: 9,000 Euro", "New paths: 30,000 Euro", "Drinking fountain: 900 Euro"
    ]
    expect(page).to have_css(".budget-results--bar.-pieces > .budget-results--free[style*='flex-grow: 100']")
  end

  it "leaves no free piece where all the money is spent" do
    proposal("Sun sail", votes: 6, price: 40_000, winner: true)

    render_results

    expect(page).to have_css(".budget-results--bar.-pieces > .budget-results--piece", count: 1)
    expect(page).to have_no_css(".budget-results--free")
  end

  it "shows every winner as a card with its place, its votes and its price" do
    example

    render_results

    expect(page).to have_css("h3.budget-results--title", text: words("winners"), exact_text: true)
    rows = page.all("ol.budget-results--ranking[role='list'] > li.budget-results--row")
    expect(rows.map { |row| row["data-piece"] }).to eq %w[0 1 2]
    expect(rows.map { |row| row.find(".budget-results--rank[aria-hidden='true']").text }).to eq %w[1 2 3]
    expect(rows.map { |row| row.find(".budget-results--number.js-count-up")["data-count"] }).to eq %w[6 5 3]
    expect(rows.map { |row| row.find(".budget-results--cost-label").text }.uniq).to eq [words("price")]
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

  it "shows the picture of a winner, and the place of a picture where it has none" do
    with_picture = proposal("Sun sail", votes: 6, price: 9_000, winner: true)
    image = with_picture.build_image(user: with_picture.author)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    proposal("New paths", votes: 5, price: 30_000, winner: true)

    render_results

    rows = page.all("li.budget-results--row")
    expect(rows.first).to have_css(".budget-results--picture img.resource-image--main")
    expect(rows.first).to have_css(".budget-results--picture .budget-results--rank", text: "1", exact_text: true)
    expect(rows.last).to have_css(".budget-results--picture .resource-image--missing-image-placeholder")
    expect(rows.last).to have_no_css("img")
  end

  it "shows the cards without pictures where proposals of the phase carry none" do
    allow_any_instance_of(ProjektPhase).to receive(:feature?).and_call_original
    allow_any_instance_of(ProjektPhase).to receive(:feature?).with("form.allow_attached_image").and_return(false)
    proposal("Sun sail", votes: 6, price: 9_000, winner: true)

    render_results

    expect(page).to have_css("li.budget-results--row.-plain .budget-results--body .budget-results--rank", text: "1")
    expect(page).to have_no_css(".budget-results--picture")
  end

  it "keeps the way to the statistics of a winner for whoever may read them" do
    allow_any_instance_of(Budget).to receive(:accepting_or_later?).and_return(true)
    sun_sail = proposal("Sun sail", votes: 6, price: 9_000, winner: true)
    allow(vc_test_controller).to receive(:current_user).and_return(create(:administrator).user)

    render_results

    expect(page).to have_css("li.budget-results--row a.budget-results--stats[data-remote='true']" \
                             "[aria-label='#{words("stats", title: "Sun sail")}']" \
                             "[href$='/budgets/#{budget.id}/investments/#{sun_sail.id}/read_stats']")
  end

  describe "the second view, the list" do
    def switch_words(key)
      I18n.t("custom.accessibility.shared.switch-view-button.#{key}")
    end

    it "lists the winners with what of the budget is gone after each" do
      example

      render_results

      lines = page.all("ol.budget-results--list[role='list'] > li.budget-results--line")
      expect(lines.map { |line| line["data-piece"] }).to eq %w[0 1 2]
      expect(lines.map { |line| line.find(".budget-results--rank[aria-hidden='true']").text }).to eq %w[1 2 3]
      expect(lines.map { |line| line.find("a.budget-results--name").text }).to eq ["Sun sail", "New paths", "Drinking fountain"]
      expect(lines.map { |line| line.find(".budget-results--votes").text }).to eq [
        words("votes", count: 6), words("votes", count: 5), words("votes", count: 3)
      ]
      expect(lines.map { |line| line.find(".budget-results--price").text }).to eq ["9,000 Euro", "30,000 Euro", "900 Euro"]
      expect(lines.map { |line| line.find(".budget-results--running-text").text }).to eq [
        words("spent", spent: "9,000", total: "40,000 Euro"),
        words("spent", spent: "39,000", total: "40,000 Euro"),
        words("spent", spent: "39,900", total: "40,000 Euro")
      ]
      expect(lines.map { |line| line.find(".budget-results--running-text strong").text }).to eq %w[9,000 39,000 39,900]
      expect(lines.map { |line| line.find(".budget-results--bar.-running .budget-results--before", visible: :all)["style"] })
        .to eq ["width: 0.0%", "width: 22.5%", "width: 97.5%"]
      expect(lines.map { |line| line.find(".budget-results--bar.-running .budget-results--fill", visible: :all)["style"] })
        .to eq ["width: 22.5%", "width: 75.0%", "width: 2.25%"]
    end

    it "shows the cards first and offers the way to the list" do
      example

      render_results

      expect(page).to have_css(".budget-results:not(.-as-list)")
      button = page.find(".budget-results--head button.js-budget-results-view[type='button']")
      expect(button["aria-label"]).to eq switch_words("to-list")
      expect(button["data-label-to-tile"]).to eq switch_words("to-tile")
      expect(button["data-cookie"]).to eq "budget_results_view"
      expect(button).to have_css("[data-view-mode='tiles'].-in-use")
      expect(button).to have_no_css("[data-view-mode='list'].-in-use")
    end

    it "shows the list to whoever chose it last" do
      example
      vc_test_controller.request.cookies["budget_results_view"] = "list"

      render_results

      expect(page).to have_css(".budget-results.-as-list")
      button = page.find("button.js-budget-results-view")
      expect(button["aria-label"]).to eq switch_words("to-tile")
      expect(button).to have_css("[data-view-mode='list'].-in-use")
      expect(button).to have_no_css("[data-view-mode='tiles'].-in-use")
    end

    it "counts no money where the budget shows none" do
      budget.update!(hide_money: true)
      proposal("Sun sail", votes: 3, price: nil, winner: true)

      render_results

      expect(page).to have_css("li.budget-results--line .budget-results--votes", text: words("votes", count: 3), exact_text: true)
      expect(page).to have_no_css(".budget-results--running")
    end

    it "offers no switch while no winner is known" do
      proposal("Sun sail", votes: 3, price: 9_000)
      vc_test_controller.request.cookies["budget_results_view"] = "list"

      render_results

      expect(page).to have_no_css(".js-budget-results-view")
      expect(page).to have_no_css(".budget-results--list")
      expect(page).to have_no_css(".budget-results.-as-list")
    end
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
    expect(page).to have_no_css(".budget-results--cost")
    expect(page).to have_no_css(".budget-results--bar.-pieces")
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
    expect(page).to have_css(".budget-results--votes .budget-results--number[data-count='75']", text: "75", exact_text: true)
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
