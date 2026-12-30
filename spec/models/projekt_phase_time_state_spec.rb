require "rails_helper"

describe ProjektPhase, "#time_state" do
  let(:phase) { build(:proposal_phase) }

  it "is finished after the last day" do
    phase.assign_attributes(start_date: 10.days.ago, end_date: 1.day.ago)

    expect(phase.time_state).to eq :finished
  end

  it "is upcoming before the first day" do
    phase.assign_attributes(start_date: 1.day.from_now, end_date: 10.days.from_now)

    expect(phase.time_state).to eq :upcoming
  end

  it "is running between the first and the last day, both included" do
    phase.assign_attributes(start_date: Time.zone.today, end_date: Time.zone.today)

    expect(phase.time_state).to eq :running
  end

  it "is running without dates" do
    phase.assign_attributes(start_date: nil, end_date: nil)

    expect(phase.time_state).to eq :running
  end
end
