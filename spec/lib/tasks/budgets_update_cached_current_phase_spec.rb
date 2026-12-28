require "rails_helper"

describe "budgets:update_cached_current_phase" do
  let(:task) { Rake::Task["budgets:update_cached_current_phase"] }

  before { task.reenable }

  it "moves the cached phase of a budget to the phase that is current today" do
    budget = create(:budget, :accepting_now, phase: "informing")

    task.invoke

    expect(budget.reload.phase).to eq("accepting")
  end

  it "takes a budget cached as finished back to the phase that is current today" do
    budget = create(:budget, :accepting_now, phase: "finished")

    task.invoke

    expect(budget.reload.phase).to eq("accepting")
  end

  it "leaves a budget finished once its last phase is over" do
    budget = create(:budget, phase: "finished")
    budget.phases.update_all(starts_at: 2.months.ago, ends_at: 1.month.ago)

    task.invoke

    expect(budget.reload.phase).to eq("finished")
  end

  it "leaves a budget finished whose phases are over and do not include the final one" do
    budget = create(:budget, phase: "finished")
    budget.phases.update_all(starts_at: 2.months.ago, ends_at: 1.month.ago)
    budget.phases.where(kind: "finished").update_all(enabled: false)

    task.invoke

    expect(budget.reload.phase).to eq("finished")
  end

  it "goes on with the other budgets where a finished one has no phases" do
    Budget::Phase.where(budget_id: create(:budget, phase: "finished").id).delete_all
    budget = create(:budget, :accepting_now, phase: "finished")

    task.invoke

    expect(budget.reload.phase).to eq("accepting")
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
