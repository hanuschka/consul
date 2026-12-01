class AddDetailsToProjektPointOfInterestPins < ActiveRecord::Migration[7.2]
  SHORT_TEXT_SETTING = "feature.general.users_can_add_pin_short_text".freeze

  def up
    add_column :projekt_point_of_interest_pins, :address, :string
    add_column :projekt_point_of_interest_pins, :created_by_staff, :boolean, default: false, null: false
    add_column :projekt_point_of_interest_pin_translations, :title, :string

    backfill_created_by_staff
    add_short_text_setting
  end

  # Before this migration citizens could not write a description, so every pin
  # with one was set by the administration, as were pins from the API (system
  # user, an API client's service user or an external reference) and from the
  # Masterportal.
  def backfill_created_by_staff
    execute <<~SQL.squish
      UPDATE projekt_point_of_interest_pins pins
      SET created_by_staff = TRUE
      WHERE pins.external_source IS NOT NULL
         OR pins.masterportal_pin_id IS NOT NULL
         OR EXISTS (
           SELECT 1 FROM users
           WHERE users.id = pins.author_id
             AND (users.system_user = TRUE OR users.username = 'masterportal'
                  OR users.email IN (SELECT service_user_email FROM api_clients
                                     WHERE service_user_email IS NOT NULL))
         )
         OR EXISTS (
           SELECT 1 FROM projekt_point_of_interest_pin_translations translations
           WHERE translations.projekt_point_of_interest_pin_id = pins.id
             AND translations.description IS NOT NULL AND translations.description <> ''
         )
    SQL
  end

  # Created here as well as by projekt_phase_settings:add_new_settings, so the
  # settings page of an existing phase works whichever way the deploy runs.
  def add_short_text_setting
    execute <<~SQL.squish
      INSERT INTO projekt_phase_settings (projekt_phase_id, key, value)
      SELECT phases.id, '#{SHORT_TEXT_SETTING}', ''
      FROM projekt_phases phases
      WHERE phases.type = 'ProjektPhase::PointOfInterestPhase'
        AND NOT EXISTS (
          SELECT 1 FROM projekt_phase_settings settings
          WHERE settings.projekt_phase_id = phases.id AND settings.key = '#{SHORT_TEXT_SETTING}'
        )
    SQL
  end

  def down
    execute "DELETE FROM projekt_phase_settings WHERE key = '#{SHORT_TEXT_SETTING}'"
    remove_column :projekt_point_of_interest_pin_translations, :title
    remove_column :projekt_point_of_interest_pins, :created_by_staff
    remove_column :projekt_point_of_interest_pins, :address
  end
end
