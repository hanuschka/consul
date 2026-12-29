class CreateSmsDeliveryCounts < ActiveRecord::Migration[7.2]
  def change
    create_table :sms_delivery_counts do |t|
      t.date :day, null: false
      t.integer :deliveries, default: 0, null: false
      t.datetime :limit_reported_at
      t.timestamps
    end

    add_index :sms_delivery_counts, :day, unique: true
  end
end
