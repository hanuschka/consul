require "rails_helper"
require Rails.root.join("db/migrate/20261201170000_set_end_date_of_event_phases_from_their_events")

describe SetEndDateOfEventPhasesFromTheirEvents do
  let(:projekt) { create(:projekt) }

  def event_phase
    ProjektPhase::EventPhase.create!(projekt: projekt, active: true)
  end

  def add_event(phase, starts_at, ends_at = nil)
    create(:projekt_event, projekt_phase: phase, datetime: starts_at, end_datetime: ends_at)
  end

  # Before this change no event set the end date, so the phases start without one.
  def without_end_date(*phases)
    phases.each { |phase| phase.update_columns(end_date: nil) }
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  it "ends an event phase with the end of its last event, in local time" do
    phase = event_phase
    add_event(phase, Time.zone.local(2026, 11, 20, 14))
    add_event(phase, Time.zone.local(2026, 11, 27, 20), Time.zone.local(2026, 11, 28, 0, 30))
    without_end_date(phase)

    migrate

    expect(phase.reload.end_date).to eq Date.new(2026, 11, 28)
  end

  it "uses the start of an event without an end time" do
    phase = event_phase
    add_event(phase, Time.zone.local(2026, 11, 27, 23, 30))
    without_end_date(phase)

    migrate

    expect(phase.reload.end_date).to eq Date.new(2026, 11, 27)
  end

  it "leaves event phases without events and other phase types alone" do
    empty = event_phase
    proposals = ProjektPhase::ProposalPhase.create!(projekt: projekt, active: true,
                                                    end_date: Date.new(2027, 1, 31))

    migrate

    expect(empty.reload.end_date).to be_nil
    expect(proposals.reload.end_date).to eq Date.new(2027, 1, 31)
  end
end
