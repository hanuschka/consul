class AddRatingsToProjektPointOfInterestPins < ActiveRecord::Migration[7.2]
  SETTINGS = %w[feature.general.pin_ratings feature.general.pin_ratings_up_only].freeze

  def up
    add_column :projekt_point_of_interest_pins, :cached_votes_total, :integer, default: 0, null: false
    add_column :projekt_point_of_interest_pins, :cached_votes_up, :integer, default: 0, null: false
    add_column :projekt_point_of_interest_pins, :cached_votes_down, :integer, default: 0, null: false

    add_rating_settings
  end

  # Created here as well as by projekt_phase_settings:add_new_settings, so the
  # settings page of an existing phase works whichever way the deploy runs.
  def add_rating_settings
    SETTINGS.each do |key|
      execute <<~SQL.squish
        INSERT INTO projekt_phase_settings (projekt_phase_id, key, value)
        SELECT phases.id, '#{key}', ''
        FROM projekt_phases phases
        WHERE phases.type = 'ProjektPhase::PointOfInterestPhase'
          AND NOT EXISTS (
            SELECT 1 FROM projekt_phase_settings settings
            WHERE settings.projekt_phase_id = phases.id AND settings.key = '#{key}'
          )
      SQL
    end
  end

  def down
    keys = SETTINGS.map { |key| "'#{key}'" }.join(", ")
    execute "DELETE FROM projekt_phase_settings WHERE key IN (#{keys})"
    remove_column :projekt_point_of_interest_pins, :cached_votes_down
    remove_column :projekt_point_of_interest_pins, :cached_votes_up
    remove_column :projekt_point_of_interest_pins, :cached_votes_total
  end
end
