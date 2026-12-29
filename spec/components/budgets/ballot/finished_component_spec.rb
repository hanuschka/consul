require "rails_helper"

describe Budgets::Ballot::FinishedComponent, type: :component do
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading }
  let(:ballot) { Budget::Ballot.create!(user: create(:user), budget: budget) }
  let(:last_day) { 1.week.from_now.to_date }

  before do
    switch_button("active")
    budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "balloting")
          .update_all(starts_at: 1.week.ago, ends_at: last_day.end_of_day + 1.second)
    heading.update!(price: 40_000)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by).and_return(nil)
  end

  def switch_button(value)
    projekt_phase.settings.find_by!(key: "feature.resource.show_ballot_finish_button").update!(value: value)
  end

  def vote(title:, price: 1_000)
    investment = create(:budget_investment, heading: heading, title: title, price: price, selected: true,
                                            feasibility: "feasible")
    Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: heading,
                             group: heading.group, budget: budget, line_weight: 1).save!(validate: false)
  end

  def words(key, **options)
    I18n.t("custom.budgets.ballot_status.#{key}", **options)
  end

  def render_finished
    render_inline(described_class.new(ballot.reload, heading))
  end

  it "lists exactly the chosen proposals, their sum and until when they can change" do
    vote(title: "Fruit trees", price: 12_000)
    vote(title: "A bench by the pond", price: 8_000)
    create(:budget_investment, heading: heading, title: "Not chosen", selected: true, feasibility: "feasible")

    render_finished

    saved = words("finish.saved", count: 2)
    hint = words("mine.hint", date: I18n.l(last_day, format: :long))
    expect(page).to have_css("h2##{described_class::TITLE_ID}", text: words("finish.title"), exact_text: true)
    expect(page).to have_css(".ballot-finished--saved", text: saved, exact_text: true)
    expect(page.all(".ballot-mine--title").map(&:text)).to eq ["Fruit trees", "A bench by the pond"]
    expect(page).to have_css(".ballot-mine--sum-value", text: "20,000 Euro", exact_text: true)
    expect(page).to have_css(".ballot-mine--hint", text: hint)
    expect(page).to have_css("button.js-shared-modal-close", text: words("finish.done"), exact_text: true)
    expect(page).to have_no_css(".ballot-finished--note")
  end

  it "says that the votes of a person who is not verified yet do not count so far" do
    vote(title: "Fruit trees")
    ballot.update_column(:conditional, true)

    render_finished

    expect(page).to have_css(".ballot-finished--note", text: I18n.t("custom.shared.conditional_vote_note"))
  end

  it "shows nothing without a choice" do
    render_finished

    expect(page).to have_no_css(".ballot-finished")
  end

  it "shows nothing while the setting is off" do
    switch_button("")
    vote(title: "Fruit trees")

    render_finished

    expect(page).to have_no_css(".ballot-finished")
  end
end
