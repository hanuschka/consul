require "rails_helper"

describe "stats:generate" do
  let(:task) { Rake::Task["stats:generate"] }
  let(:budget_stats) { double("budget stats", generate: nil) }
  let(:poll_stats) { double("poll stats", generate: nil) }

  before do
    task.reenable
    allow(Budget::Stats).to receive(:new).and_return(budget_stats)
    allow(Poll::Stats).to receive(:new).and_return(poll_stats)
  end

  context "without an administrator" do
    before { Administrator.delete_all }

    it "generates nothing" do
      create(:budget, :accepting_now)
      create(:poll)

      expect { task.invoke }.not_to output.to_stdout

      expect(Budget::Stats).not_to have_received(:new)
      expect(Poll::Stats).not_to have_received(:new)
    end
  end

  context "with an administrator" do
    before { create(:administrator) }

    it "generates the stats of budgets and polls" do
      budget = create(:budget, :accepting_now)
      poll = create(:poll)

      expect { task.invoke }.to output(/\./).to_stdout

      expect(Budget::Stats).to have_received(:new).with(budget)
      expect(Poll::Stats).to have_received(:new).with(poll)
      expect(budget_stats).to have_received(:generate).at_least(:once)
      expect(poll_stats).to have_received(:generate).at_least(:once)
    end

    it "reports a record whose stats fail and carries on with the others" do
      failing = create(:budget, :accepting_now)
      working = create(:budget, :accepting_now)
      allow(Budget::Stats).to receive(:new).with(failing).and_raise(StandardError, "stats exploded")

      expect { task.invoke }.to output(/!/).to_stdout

      expect(Budget::Stats).to have_received(:new).with(working)
      expect(budget_stats).to have_received(:generate).at_least(:once)
    end

    it "does not fail a poll because a budget failed" do
      create(:budget, :accepting_now)
      poll = create(:poll)
      allow(Budget::Stats).to receive(:new).and_raise(StandardError, "stats exploded")

      expect { task.invoke }.to output(/!/).to_stdout

      expect(Poll::Stats).to have_received(:new).with(poll)
    end
  end
end
