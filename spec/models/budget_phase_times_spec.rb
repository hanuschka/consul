require "rails_helper"

# A phase of a budget starts and ends at a time of day, not only at midnight.
describe Budget, "phases with a time of day" do
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:noon) { Time.zone.local(2027, 3, 10, 12, 0) }

  after { travel_back }

  # Exactly these phases, one after the other: { "selecting" => [start, end] }.
  def schedule(periods)
    budget.phases.where.not(kind: periods.keys).update_all(enabled: false)
    periods.each do |kind, (starts_at, ends_at)|
      budget.phases.where(kind: kind).update_all(enabled: true, starts_at: starts_at, ends_at: ends_at)
    end
  end

  def at(time)
    travel_to(time)
    Budget.find(budget.id)
  end

  def phase_at(time)
    at(time).current_phase.kind
  end

  it "moves on to the next phase at the minute the phase ends" do
    schedule("selecting" => [noon - 5.days, noon + 2.hours], "valuating" => [noon + 2.hours, noon + 5.days])

    expect(phase_at(noon + 2.hours - 1.minute)).to eq "selecting"
    expect(phase_at(noon + 2.hours)).to eq "valuating"
    expect(at(noon + 2.hours - 1.minute)).to be_selecting
    expect(at(noon + 2.hours)).not_to be_selecting
  end

  it "runs a phase that lasts two hours of one day" do
    schedule("valuating" => [noon - 5.days, noon - 2.hours],
             "publishing_prices" => [noon - 2.hours, noon],
             "balloting" => [noon, noon + 5.days])

    expect(phase_at(noon - 2.hours - 1.minute)).to eq "valuating"
    expect(phase_at(noon - 1.hour)).to eq "publishing_prices"
    expect(at(noon - 1.minute)).not_to be_balloting
    expect(at(noon)).to be_balloting
  end

  it "keeps a phase with dates only current from its first to its last day" do
    first = Time.zone.local(2027, 3, 10)
    schedule("accepting" => [first - 5.days, first], "reviewing" => [first, first + 3.days],
             "selecting" => [first + 3.days, first + 9.days])

    expect(phase_at(first - 1.second)).to eq "accepting"
    expect(phase_at(first)).to eq "reviewing"
    expect(phase_at(first + 3.days - 1.second)).to eq "reviewing"
    expect(phase_at(first + 3.days)).to eq "selecting"
  end

  it "has not begun on its first day before its first phase starts" do
    schedule("accepting" => [noon, noon + 5.days])

    expect(at(noon - 1.minute)).to be_not_started
    expect(at(noon - 1.minute)).not_to be_accepting
    expect(at(noon)).to be_accepting
  end

  it "is past its last phase once this has ended during the day" do
    schedule("accepting" => [noon - 5.days, noon - 1.day], "finished" => [noon - 1.day, noon])

    expect(phase_at(noon + 1.hour)).to eq "finished"
  end

  it "saves two phases on the same day and lets the end of one be the start of the next" do
    schedule("publishing_prices" => [noon - 3.days, noon - 1.day],
             "balloting" => [noon - 1.day, noon + 5.days])
    prices = budget.phases.publishing_prices

    expect(prices.update(starts_at: noon - 2.hours, ends_at: noon)).to be true
    expect(budget.phases.balloting.reload.starts_at).to eq noon
  end

  describe "taking part" do
    let(:user) { create(:user, :verified) }

    def problem_at(time)
      travel_to(time)
      ProjektPhase.find(projekt_phase.id).permission_problem(user)
    end

    it "closes with the last phase, not only at the end of the day" do
      schedule("balloting" => [noon - 5.days, noon])

      expect(problem_at(noon - 1.minute)).to be_nil
      expect(problem_at(noon)).to eq :phase_expired
    end

    it "opens with the first phase, not already in the morning" do
      schedule("accepting" => [noon, noon + 5.days])

      expect(problem_at(noon - 1.minute)).to eq :phase_not_current
      expect(problem_at(noon)).to be_nil
    end

    it "stays open to the end of the last day where the phase has no time" do
      schedule("balloting" => [noon - 5.days, Time.zone.local(2027, 3, 11)])

      expect(problem_at(Time.zone.local(2027, 3, 10, 23, 59))).to be_nil
      expect(problem_at(Time.zone.local(2027, 3, 11))).to eq :phase_expired
    end

    it "tells the phase apart from a running one until it begins" do
      schedule("accepting" => [noon, noon + 5.days])
      travel_to(noon - 1.minute)
      expect(ProjektPhase.find(projekt_phase.id).time_state).to eq :upcoming

      travel_to(noon)
      expect(ProjektPhase.find(projekt_phase.id).time_state).to eq :running
    end
  end

  describe "the start and the end as people read them" do
    let(:phase) { budget.phases.accepting }

    it "names the day alone where the phase changes at midnight" do
      phase.assign_attributes(starts_at: Time.zone.local(2027, 3, 10), ends_at: Time.zone.local(2027, 3, 13))

      expect(phase.start_label(format: "%d.%m.%Y")).to eq "10.03.2027"
      expect(phase.end_label(format: "%d.%m.%Y")).to eq "12.03.2027"
    end

    it "adds the time where the phase changes during the day" do
      phase.assign_attributes(starts_at: noon - 2.hours, ends_at: noon)

      I18n.with_locale(:de) do
        expect(phase.start_label(format: "%d.%m.%Y")).to eq "10.03.2027, 10:00 Uhr"
        expect(phase.end_label(format: "%d.%m.%Y")).to eq "10.03.2027, 12:00 Uhr"
      end
      I18n.with_locale(:en) { expect(phase.end_label(format: "%d.%m.%Y")).to eq "10.03.2027, 12:00" }
    end

    it "is empty without a date" do
      phase.assign_attributes(starts_at: nil, ends_at: nil)

      expect(phase.start_label).to be_nil
      expect(phase.end_label).to be_nil
    end
  end
end
