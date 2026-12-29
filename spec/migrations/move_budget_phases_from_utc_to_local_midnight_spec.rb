require "rails_helper"
require Rails.root.join("db/migrate/20261229190000_move_budget_phases_from_utc_to_local_midnight")

describe MoveBudgetPhasesFromUtcToLocalMidnight do
  it "moves a midnight in UTC to the midnight of the same day here and leaves the rest alone" do
    phases = create(:budget_phase).reload.budget.phases
    phases.accepting.update_columns(starts_at: Time.utc(2027, 1, 10), ends_at: Time.utc(2027, 7, 10))
    phases.reviewing.update_columns(starts_at: Time.zone.local(2027, 7, 10), ends_at: Time.zone.local(2027, 7, 12))

    ActiveRecord::Migration.suppress_messages { described_class.new.up }

    expect(phases.accepting.reload).to have_attributes(starts_at: Time.zone.local(2027, 1, 10),
                                                       ends_at: Time.zone.local(2027, 7, 10))
    expect(phases.reviewing.reload).to have_attributes(starts_at: Time.zone.local(2027, 7, 10),
                                                       ends_at: Time.zone.local(2027, 7, 12))
  end
end
