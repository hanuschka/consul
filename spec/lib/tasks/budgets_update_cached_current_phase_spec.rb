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
end
