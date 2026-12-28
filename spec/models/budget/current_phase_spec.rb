require "rails_helper"

describe Budget, "#current_phase" do
  let(:budget) { create(:budget_phase, active: true).reload.budget }
  let(:start) { Time.zone.local(2027, 2, 1) }

  # Four stages of a week each, the first one begins on 1 February.
  before do
    kinds = %w[accepting selecting balloting finished]
    budget.phases.where.not(kind: kinds).update_all(enabled: false, starts_at: start - 1.year,
                                                    ends_at: start - 11.months)
    kinds.each_with_index do |kind, index|
      budget.phases.where(kind: kind).update_all(starts_at: start + index.weeks,
                                                 ends_at: start + (index + 1).weeks)
    end
  end

  def on(time, &block)
    travel_to(time) { block.call(Budget.find(budget.id)) }
  end

  context "before its first stage begins" do
    it "waits at the first stage, not at the last one" do
      on(start - 1.month) do |waiting|
        expect(waiting).to be_not_started
        expect(waiting.current_phase.kind).to eq("accepting")
      end
    end

    it "waits until the last minute of the day before" do
      on(start - 1.minute) do |waiting|
        expect(waiting).to be_not_started
        expect(waiting.current_phase.kind).to eq("accepting")
      end
    end

    it "marks no stage as running" do
      on(start - 1.day) do |waiting|
        expect(waiting.phases.select(&:current?)).to be_empty
      end
    end

    it "is open for nothing and finished with nothing" do
      Budget::Phase::PHASE_KINDS.without("informing").each do |kind|
        budget.phases.update_all(enabled: false)
        budget.phases.where(kind: kind).update_all(enabled: true, starts_at: start, ends_at: start + 1.week)

        on(start - 1.day) { |waiting| expect(waiting.public_send("#{kind}?")).to be(false), kind }
      end
    end
  end

  it "is in each stage from its first day on" do
    %w[accepting selecting balloting finished].each_with_index do |kind, index|
      on(start + index.weeks + 1.minute) do |running|
        expect(running).not_to be_not_started
        expect(running.current_phase.kind).to eq(kind)
        expect(running.public_send("#{kind}?")).to be(true)
        expect(running.phases.select(&:current?).map(&:kind)).to eq([kind])
      end
    end
  end

  it "has started as soon as any stage runs, even if an earlier one still lies ahead" do
    budget.phases.where(kind: "accepting").update_all(starts_at: start + 1.year, ends_at: start + 2.years)

    on(start + 8.days) do |running|
      expect(running).not_to be_not_started
      expect(running.current_phase.kind).to eq("selecting")
      expect(running).to be_selecting
    end
  end

  it "stays at the last stage once that is over" do
    on(start + 1.year) do |over|
      expect(over).not_to be_not_started
      expect(over.current_phase.kind).to eq("finished")
      expect(over).to be_finished
    end
  end

  it "counts as started without any dates" do
    budget.phases.update_all(starts_at: nil, ends_at: nil)

    on(start) do |undated|
      expect(undated).not_to be_not_started
      expect(undated.current_phase.kind).to eq("finished")
    end
  end
end
