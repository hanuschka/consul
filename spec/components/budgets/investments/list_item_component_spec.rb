require "rails_helper"

describe Budgets::Investments::ListItemComponent, type: :component do
  let(:investment) { create(:budget_investment) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  def render_card
    render_inline(Budgets::Investments::ListItemComponent.new(budget_investment: investment.reload,
                                                              budget_investment_ids: [investment.id],
                                                              ballot: nil))
  end

  it "shows the sentiment as a pill that carries the sentiment's colour" do
    sentiment = Sentiment.create!(projekt_phase: create(:proposal).projekt_phase, name: "Important", color: "#2e7d32")
    investment.update_column(:sentiment_id, sentiment.id)

    render_card

    expect(page).to have_css(".resource-item--header .resource-item--sentiment-pill[style*='#2e7d32']",
                             text: "Important")
  end

  # The phase of a budget follows the dates of its phases, the prices follow its column.
  def move_to(kind)
    budget = investment.budget
    budget.phases.update_all(enabled: true, starts_at: 2.months.ago, ends_at: 1.month.ago)
    budget.phases.find_by(kind: kind).update_columns(starts_at: 1.day.ago, ends_at: 1.month.from_now)
    budget.update_columns(phase: kind)
  end

  def status_pill
    ".resource-item--header .resource-item--pills .resource-item--pill"
  end

  def status_text(key)
    I18n.t("custom.budgets.investments.statuses.card.#{key}")
  end

  it "says where the review stands as a pill over the image and leaves the note out of the foot" do
    move_to("accepting")

    render_card

    expect(page).to have_css("#{status_pill}.-dot", text: status_text(:submitted))
    expect(page).not_to have_css(".callout")
    expect(page).not_to have_css(".resource-item--footer")
  end

  it "says that an investment is under review" do
    move_to("valuating")

    render_card

    expect(page).to have_css("#{status_pill}.-dot[style*='#c98a04']", text: status_text(:in_review))
  end

  it "says that an investment does not meet the criteria, without a foot" do
    move_to("valuating")
    investment.update_columns(feasibility: "unfeasible", valuation_finished: true)

    render_card

    expect(page).to have_css("#{status_pill}.-dot[style*='#b3261e']", text: status_text(:unfeasible))
    expect(page).not_to have_css(".resource-item--footer")
  end

  it "tells the supports of an investment under review in the line of the author and to a row" do
    move_to("valuating")
    investment.update_columns(feasibility: "feasible", physical_votes: 14)

    render_card

    words = I18n.t("custom.shared.support.supports_count", count: 14)
    expect(page).to have_css(".resource-item--author-row > .dt-author-count[title='#{words}']", text: "14")
    expect(page).to have_css(".resource-item--author-row > .resource-item--author.-dated time",
                             text: I18n.l(investment.created_at, format: :date_only))
    # A tile shows no foot: this one holds nothing but the status line of the row.
    expect(page).to have_css(".resource-item--footer.-row-only > .resource-item--row-status " \
                             "p.dt-row-status i.fa-thumbs-up[aria-hidden='true']")
    expect(page).to have_css(".resource-item--footer.-row-only p.dt-row-status span", exact_text: words)
    expect(page).not_to have_css(".resource-item--footer-section")
    expect(page).not_to have_css(".resource-item--date")
  end

  it "keeps the supports off the card of an investment that does not meet the criteria" do
    move_to("valuating")
    investment.update_columns(feasibility: "unfeasible", physical_votes: 14)

    render_card

    expect(page).not_to have_css(".dt-author-count")
    expect(page).not_to have_css(".resource-item--footer")
    expect(page).to have_css(".resource-item--author.-dated")
  end

  it "offers the support of the cards while the budget collects supports" do
    move_to("selecting")
    investment.update_columns(feasibility: "feasible", valuation_finished: true)

    render_card

    expect(page).to have_css("#{status_pill}.-dot[style*='#2e7d32']", text: status_text(:feasible))
    expect(page).to have_css(".resource-item--footer #budget_investment_#{investment.id}_votes.supports-container " \
                             ".supports.-counter .dt-support-button")
    expect(page).not_to have_css(".button-support")
  end

  it "names the winners of a finished budget and tells price and votes in one row" do
    move_to("finished")
    investment.update_columns(feasibility: "feasible", selected: true, winner: true, price: 9000)

    render_card

    expect(page).to have_css("#{status_pill}.-winner .fa-star")
    expect(page).to have_css("#{status_pill}.-winner", text: status_text(:winner))
    expect(page).to have_css(".resource-item--footer .dt-card-facts .dt-card-facts--price", text: investment.reload.formatted_price)
    expect(page).to have_css(".dt-card-facts .dt-card-facts--votes", text: I18n.t("custom.budgets.investments.investment.supports", count: 0))
    expect(page).not_to have_css(".resource-item--footer button")
  end

  it "shows no status on an investment that met the criteria and did not win" do
    move_to("finished")
    investment.update_columns(feasibility: "feasible", selected: true, price: 4000)

    render_card

    expect(page).not_to have_css(".resource-item--pill")
    expect(page).to have_css(".dt-card-facts .dt-card-facts--price", text: investment.reload.formatted_price)
  end

  it "offers the vote of the ballot in the look of the cards, the price above the button" do
    move_to("balloting")
    investment.update_columns(feasibility: "feasible", selected: true, price: 12_000)
    user = create(:user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
    ballot = Budget::Ballot.create!(user: user, budget: investment.budget)

    render_inline(Budgets::Investments::ListItemComponent.new(budget_investment: investment.reload,
                                                              budget_investment_ids: [investment.id],
                                                              ballot: ballot))

    holder = ".resource-item--footer #budget_investment_#{investment.id}_ballot.supports-container.js-support-holder"
    expect(page).to have_css("#{holder} .supports.-counter .dt-support-price", text: investment.formatted_price)
    expect(page).to have_css("#{holder} .dt-support-button")
    expect(page).not_to have_css(".price-section")
    expect(page).not_to have_css(".dt-card-facts")
  end

  it "leads visitors of a ballot to the sign-in" do
    move_to("balloting")
    investment.update_columns(feasibility: "feasible", selected: true, price: 12_000)

    render_card

    expect(page).to have_css("#budget_investment_#{investment.id}_ballot a.dt-support-button[href='/users/sign_in']")
  end

  it "puts the status and the sentiment side by side" do
    move_to("accepting")
    sentiment = Sentiment.create!(projekt_phase: create(:proposal).projekt_phase, name: "Important", color: "#2e7d32")
    investment.update_column(:sentiment_id, sentiment.id)

    render_card

    expect(page).to have_css(".resource-item--pills > *", count: 2)
    expect(page).to have_css(".resource-item--pills .resource-item--pill + .resource-item--sentiment-pill")
  end

  def attach_map(map_location)
    map_location.card_image.attach(io: File.open(file_fixture("clippy.jpg")), filename: "map.jpg",
                                   content_type: "image/jpeg",
                                   metadata: { attribution: "© OpenStreetMap contributors" })
  end

  it "shows the map with the place of an investment without photo, the marker by sentiment and topic" do
    phase = investment.projekt_phase
    phase.settings.find_or_initialize_by(key: "feature.form.allow_attached_image").update!(value: "active")
    sentiment = Sentiment.create!(projekt_phase: phase, name: "Important", color: "#2e7d32")
    investment.update_column(:sentiment_id, sentiment.id)
    investment.projekt_labels << ProjektLabel.create!(projekt_phase: phase, name: "Sport", icon: "futbol")
    attach_map(create(:map_location, mappable: investment))

    render_card

    expect(page).to have_css(".resource-image.-map img.resource-image--main")
    expect(page).to have_css(".resource-image--map-pin .map-icon.icon-futbol[style*='#2e7d32']", visible: :all)
    expect(page).not_to have_css(".image-credit-label")
    expect(page).to have_css("li.resource-item[data-map-credit='© OpenStreetMap contributors']")
  end
end
