class AddDetailsToProjektPointOfInterestPins < ActiveRecord::Migration[7.2]
  def up
    add_column :projekt_point_of_interest_pins, :address, :string
    add_column :projekt_point_of_interest_pins, :created_by_staff, :boolean, default: false, null: false
    add_column :projekt_point_of_interest_pin_translations, :title, :string

    # Pins from the API or from the Masterportal were set by the administration.
    execute <<~SQL.squish
      UPDATE projekt_point_of_interest_pins
      SET created_by_staff = TRUE
      WHERE external_source IS NOT NULL OR masterportal_pin_id IS NOT NULL
    SQL
  end

  def down
    remove_column :projekt_point_of_interest_pin_translations, :title
    remove_column :projekt_point_of_interest_pins, :created_by_staff
    remove_column :projekt_point_of_interest_pins, :address
  end
end
