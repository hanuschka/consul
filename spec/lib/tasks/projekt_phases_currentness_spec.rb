require "rails_helper"

describe "projekt_phases:check_currentness_change" do
  let(:task) { Rake::Task["projekt_phases:check_currentness_change"] }

  before { task.reenable }

  def stale(record)
    record.update_columns(updated_at: 2.days.ago)
    record
  end

  def touched?(record)
    record.reload.updated_at > 1.hour.ago
  end

  it "touches a phase that starts today" do
    phase = stale(create(:projekt_phase, start_date: Date.current))

    task.invoke

    expect(touched?(phase)).to be true
  end

  it "touches a phase that ended yesterday" do
    phase = stale(create(:projekt_phase, start_date: Date.current - 10, end_date: Date.current - 1))

    task.invoke

    expect(touched?(phase)).to be true
  end

  it "leaves phases that neither start today nor ended yesterday alone" do
    running = stale(create(:projekt_phase, start_date: Date.current - 5, end_date: Date.current + 5))
    ended_earlier = stale(create(:projekt_phase, start_date: Date.current - 10, end_date: Date.current - 2))
    starting_tomorrow = stale(create(:projekt_phase, start_date: Date.current + 1))

    task.invoke

    expect([running, ended_earlier, starting_tomorrow].map { |phase| touched?(phase) }).to all(be false)
  end

  it "touches a projekt whose total duration starts today" do
    projekt = stale(create(:projekt, total_duration_start: Date.current, total_duration_end: Date.current + 1.month))

    task.invoke

    expect(touched?(projekt)).to be true
  end

  it "touches a projekt whose total duration ended yesterday" do
    projekt = stale(create(:projekt, total_duration_start: Date.current - 1.month, total_duration_end: Date.current - 1))

    task.invoke

    expect(touched?(projekt)).to be true
  end

  it "leaves a projekt in the middle of its duration alone" do
    projekt = stale(create(:projekt, total_duration_start: Date.current - 1.month,
                                     total_duration_end: Date.current + 1.month))

    task.invoke

    expect(touched?(projekt)).to be false
  end
end
