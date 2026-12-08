class AddLocationTypeToOffers < ActiveRecord::Migration[7.2]
  def change
    add_column :offers, :location_type, :string, default: "on_site", null: false
  end
end
