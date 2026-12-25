require "rails_helper"

describe "budgets:update_cached_current_phase" do
  let(:task) { Rake::Task["budgets:update_cached_current_phase"] }

  before { task.reenable }

  it "moves the cached phase of a budget to the phase that is current today" do
    budget = create(:budget, :accepting_now, phase: "informing")

    task.invoke

    expect(budget.reload.phase).to eq("accepting")
  end

  it "leaves a finished budget alone even if another phase is current" do
    budget = create(:budget, :accepting_now, phase: "finished")

    task.invoke

    expect(budget.reload.phase).to eq("finished")
  end

  it "does not cache a budget that has not begun as finished" do
    budget = create(:budget, phase: "accepting")
    budget.phases.update_all(starts_at: 1.month.from_now, ends_at: 2.months.from_now)

    task.invoke

    expect(budget.reload.phase).to eq("informing")
  end

  it "takes back the finished phase of a budget that has not begun" do
    budget = create(:budget, phase: "finished")
    budget.phases.update_all(starts_at: 1.month.from_now, ends_at: 2.months.from_now)

    task.invoke

    expect(budget.reload.phase).to eq("informing")
  end
end
