require "rails_helper"

describe Pages::Projekts::BudgetHeadDetailsComponent, type: :component do
  let(:budget) { create(:budget_phase, active: true).reload.budget }

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.reload
  end

  def step_text(number, total, kind)
    I18n.t("custom.budgets.phase_head.step", number: number, total: total,
                                             name: budget.phases.find_by(kind: kind).name)
  end

  it "tells the step the budget is in and the money it has to give" do
    open_step("balloting")
    budget.heading.update!(price: 40_000)

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--step", text: step_text(7, 9, "balloting"), exact_text: true)
    expect(page).to have_css(".phase-head--amount",
                             text: I18n.t("custom.budgets.phase_head.amount", amount: "40,000 Euro"),
                             exact_text: true)
  end

  it "names the time of the next step where the step ends during the day" do
    noon = Time.zone.local(2027, 3, 10, 12, 0)
    budget.phases.where.not(kind: %w[publishing_prices balloting]).update_all(enabled: false)
    budget.phases.where(kind: "publishing_prices").update_all(starts_at: noon - 2.hours, ends_at: noon)
    budget.phases.where(kind: "balloting").update_all(starts_at: noon, ends_at: noon + 5.days)

    travel_to(noon - 1.hour) { render_inline(described_class.new(Budget.find(budget.id))) }

    expect(page).to have_content("12:00")
  end

  it "names the money as the whole budget once the vote is over" do
    open_step("finished")
    budget.heading.update!(price: 40_000)

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--amount",
                             text: I18n.t("custom.budgets.phase_head.amount_total", amount: "40,000 Euro"),
                             exact_text: true)
  end

  it "names the votes of each voter instead of the money while a vote by votes runs" do
    open_step("balloting")
    budget.update_columns(voting_style: "approval")
    budget.heading.update!(price: 40_000, max_ballot_lines: 2)

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--amount",
                             text: I18n.t("custom.budgets.phase_head.votes.approval", count: 2),
                             exact_text: true)
    expect(page).to have_no_content("Euro")
  end

  it "says that votes can be handed out freely where they can" do
    open_step("balloting")
    budget.update_columns(voting_style: "distributed")
    budget.heading.update!(max_ballot_lines: 5)

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--amount",
                             text: I18n.t("custom.budgets.phase_head.votes.distributed", count: 5),
                             exact_text: true)
  end

  it "keeps the money of a vote by votes outside of the vote" do
    open_step("selecting")
    budget.update_columns(voting_style: "approval")
    budget.heading.update!(price: 40_000)

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--amount",
                             text: I18n.t("custom.budgets.phase_head.amount", amount: "40,000 Euro"),
                             exact_text: true)
  end

  it "counts only the steps that are switched on" do
    budget.phases.where(kind: %w[reviewing valuating publishing_prices]).update_all(enabled: false)
    open_step("balloting")

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--step", text: step_text(4, 6, "balloting"), exact_text: true)
  end

  it "leaves the count out where the budget has a single step" do
    budget.phases.where.not(kind: "accepting").update_all(enabled: false)
    open_step("accepting")

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--step", text: budget.phases.find_by(kind: "accepting").name,
                                                  exact_text: true)
  end

  it "leaves the money out where the budget hides it" do
    open_step("balloting")
    budget.update!(hide_money: true)

    render_inline(described_class.new(budget))

    expect(page).to have_css(".phase-head--step")
    expect(page).to have_no_css(".phase-head--amount")
  end

  it "renders nothing without a budget" do
    render_inline(described_class.new(nil))

    expect(page).to have_no_css("span")
  end
end
