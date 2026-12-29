class CreateGeocodingAddresses < ActiveRecord::Migration[7.2]
  def change
    create_table :geocoding_addresses do |t|
      t.string :oid, null: false
      t.string :street, null: false
      t.string :house_number, null: false
      t.string :postcode
      t.string :place
      t.decimal :latitude, precision: 10, scale: 7, null: false
      t.decimal :longitude, precision: 10, scale: 7, null: false
      t.string :search_text, null: false
      t.timestamps
    end
    add_index :geocoding_addresses, :oid, unique: true
    add_index :geocoding_addresses, :search_text, using: :gin, opclass: :gin_trgm_ops
    add_index :geocoding_addresses, [:latitude, :longitude]
  end
end
