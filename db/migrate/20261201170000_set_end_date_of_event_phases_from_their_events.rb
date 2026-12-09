class SetEndDateOfEventPhasesFromTheirEvents < ActiveRecord::Migration[7.2]
  # Event phases had no way to get an end date, so they kept showing as running after
  # their last event. From now on every event change keeps the date; this fills it in
  # once for the phases that already have events.
  def up
    time_zone = connection.quote(Time.zone.tzinfo.name)

    execute <<~SQL
      UPDATE projekt_phases
      SET end_date = last_events.end_date, updated_at = NOW()
      FROM (
        SELECT projekt_phase_id,
               MAX(((COALESCE(end_datetime, datetime) AT TIME ZONE 'UTC') AT TIME ZONE #{time_zone})::date) AS end_date
        FROM projekt_events
        WHERE projekt_phase_id IS NOT NULL
          AND COALESCE(end_datetime, datetime) IS NOT NULL
        GROUP BY projekt_phase_id
      ) last_events
      WHERE projekt_phases.id = last_events.projekt_phase_id
        AND projekt_phases.type = 'ProjektPhase::EventPhase'
        AND projekt_phases.end_date IS DISTINCT FROM last_events.end_date
    SQL
  end

  def down
  end
end
