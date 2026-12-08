require "rails_helper"

describe ProjektPhase::EventPhase, "end date" do
  let(:phase) { ProjektPhase::EventPhase.create!(projekt: create(:projekt), active: true) }

  around { |example| travel_to(Time.zone.local(2026, 12, 1, 12)) { example.run } }

  def add_event(to: phase, **attributes)
    create(:projekt_event, projekt_phase: to, **attributes)
  end

  it "ends the phase with an event that is over, so the phase no longer runs" do
    add_event(datetime: Time.zone.local(2026, 11, 27, 14), end_datetime: Time.zone.local(2026, 11, 27, 16))

    phase.reload

    expect(phase.end_date).to eq Date.new(2026, 11, 27)
    expect(phase).to be_expired
    expect(phase).not_to be_current
  end

  it "takes the end of the last event and leaves the start of the phase alone" do
    phase.update!(start_date: Date.new(2026, 10, 1))
    add_event(datetime: Time.zone.local(2026, 11, 27, 14))
    add_event(datetime: Time.zone.local(2026, 12, 10, 18), end_datetime: Time.zone.local(2026, 12, 11, 1))

    phase.reload

    expect(phase.start_date).to eq Date.new(2026, 10, 1)
    expect(phase.end_date).to eq Date.new(2026, 12, 11)
    expect(phase).to be_current
  end

  it "uses the start of an event without an end time" do
    add_event(datetime: Time.zone.local(2026, 12, 20, 18), end_datetime: nil)

    expect(phase.reload.end_date).to eq Date.new(2026, 12, 20)
  end

  it "counts the local date of an event that ends after midnight" do
    add_event(datetime: Time.zone.local(2026, 11, 27, 20), end_datetime: Time.zone.local(2026, 11, 28, 0, 30))

    expect(phase.reload.end_date).to eq Date.new(2026, 11, 28)
  end

  it "follows an event that is moved to a later date" do
    event = add_event(datetime: Time.zone.local(2026, 11, 27, 14))

    event.update!(datetime: Time.zone.local(2026, 12, 20, 14))

    expect(phase.reload.end_date).to eq Date.new(2026, 12, 20)
    expect(phase).to be_current
  end

  it "clears the end date again when the last event is deleted" do
    event = add_event(datetime: Time.zone.local(2026, 11, 27, 14))

    event.destroy!

    expect(phase.reload.end_date).to be_nil
    expect(phase).to be_current
  end

  it "recalculates both phases when an event moves to another phase" do
    other_phase = ProjektPhase::EventPhase.create!(projekt: phase.projekt, active: true)
    add_event(datetime: Time.zone.local(2026, 11, 20, 14))
    moving = add_event(datetime: Time.zone.local(2026, 12, 20, 14))

    moving.update!(projekt_phase: other_phase)

    expect(phase.reload.end_date).to eq Date.new(2026, 11, 20)
    expect(other_phase.reload.end_date).to eq Date.new(2026, 12, 20)
  end
end
