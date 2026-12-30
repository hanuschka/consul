# Dates sent through the bulk update of the API were stored as midnight in UTC, one or
# two hours into the day. Phases now begin and end at the minute, so these rows move to
# the midnight they were meant for. A date set anywhere else is no midnight in UTC.
class MoveBudgetPhasesFromUtcToLocalMidnight < ActiveRecord::Migration[7.2]
  def up
    %w[starts_at ends_at].each do |column|
      execute <<~SQL.squish
        UPDATE budget_phases
        SET #{column} = (#{column}::date)::timestamp AT TIME ZONE 'Europe/Berlin' AT TIME ZONE 'UTC'
        WHERE #{column}::time = '00:00:00'
      SQL
    end
  end

  def down
  end
end
